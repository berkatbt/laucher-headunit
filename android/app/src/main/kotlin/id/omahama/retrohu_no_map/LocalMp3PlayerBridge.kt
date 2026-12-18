package id.omahama.retrohu_no_map

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.audiofx.Visualizer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.ArrayDeque
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sqrt

class LocalMp3PlayerBridge(
    private val activity: Activity,
    messenger: io.flutter.plugin.common.BinaryMessenger
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private data class AudioTrack(val uri: String, val fileName: String)

    private data class TrackTags(
        val title: String,
        val artist: String?,
        val album: String?,
        val durationMs: Long,
        val artwork: ByteArray?,
        val error: String?
    )

    private val context = activity.applicationContext
    private val preferences = context.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val spectrumEventChannel = EventChannel(messenger, SPECTRUM_EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val spectrumStreamHandler = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            spectrumEventSink = events
            events?.success(spectrumBands)
        }

        override fun onCancel(arguments: Any?) {
            spectrumEventSink = null
        }
    }

    private var eventSink: EventChannel.EventSink? = null
    private var spectrumEventSink: EventChannel.EventSink? = null
    private var visualizerPermissionResult: MethodChannel.Result? = null
    private var visualizer: Visualizer? = null
    private var visualizerPermissionGranted = false
    private var visualizerError: String? = null
    @Volatile private var spectrumBands: List<Double> =
        List(SPECTRUM_BAND_COUNT) { 0.0 }
    private var folderUri: Uri? = preferences.getString(KEY_FOLDER_URI, null)?.let(Uri::parse)
    private var folderName: String? = null
    private var tracks = emptyList<AudioTrack>()
    private var currentIndex = -1
    private var currentTitle: String? = null
    private var currentArtist: String? = null
    private var currentAlbum: String? = null
    private var metadataError: String? = null
    private var artwork: ByteArray? = null
    private var durationMs = 0L
    private var positionMs = 0L
    private var isScanning = false
    private var hasScanned = false
    private var isPreparing = false
    private var isPrepared = false
    private var isPlaying = false
    private var shuffleEnabled = false
    private var repeatEnabled = false
    private var errorMessage: String? = null
    private var selectionGeneration = 0
    private var scanGeneration = 0
    private var player: MediaPlayer? = null

    private val progressRunnable = object : Runnable {
        override fun run() {
            val currentPlayer = player
            if (!isPlaying || !isPrepared || currentPlayer == null) return

            positionMs = currentPlayer.currentPosition.toLong()
            emitState(includeArtwork = false)
            mainHandler.postDelayed(this, PROGRESS_INTERVAL_MS)
        }
    }

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        spectrumEventChannel.setStreamHandler(spectrumStreamHandler)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getState" -> {
                ensureScanned()
                refreshVisualizerPermission()
                result.success(snapshot(includeArtwork = true))
            }
            "requestVisualizerPermission" -> requestVisualizerPermission(result)
            "selectFolder" -> openFolderPicker(result)
            "selectTrack" -> {
                val index = call.argument<Int>("index")
                if (index == null || index !in tracks.indices) {
                    result.error("invalid_track", "The selected MP3 is no longer available.", null)
                } else {
                    selectTrack(index, autoplay = true)
                    result.success(null)
                }
            }
            "playPause" -> {
                playPause(result)
            }
            "previous" -> {
                skipPrevious()
                result.success(null)
            }
            "next" -> {
                skipNext()
                result.success(null)
            }
            "toggleShuffle" -> {
                shuffleEnabled = !shuffleEnabled
                emitState(includeArtwork = false)
                result.success(null)
            }
            "toggleRepeat" -> {
                repeatEnabled = !repeatEnabled
                emitState(includeArtwork = false)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        ensureScanned()
        emitState(includeArtwork = true)
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ) {
        if (requestCode != VISUALIZER_PERMISSION_REQUEST_CODE) return
        val result = visualizerPermissionResult
        visualizerPermissionResult = null
        visualizerPermissionGranted =
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        if (visualizerPermissionGranted) {
            visualizerError = null
            if (isPrepared) player?.let(::attachVisualizer)
        } else {
            visualizerError =
                "Microphone permission was denied. The track still plays without the spectrum."
            releaseVisualizer()
        }
        emitState(includeArtwork = false)
        result?.success(visualizerPermissionGranted)
    }

    fun handleActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ): Boolean {
        if (requestCode != FOLDER_REQUEST_CODE) return false
        if (resultCode != Activity.RESULT_OK) {
            emitState(includeArtwork = true)
            return true
        }

        val uri = data?.data
        if (uri == null) {
            errorMessage = "Android did not return a folder."
            emitState(includeArtwork = true)
            return true
        }

        val readPermission = data.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
        if (readPermission == 0) {
            errorMessage = "Read access was not granted for that folder."
            emitState(includeArtwork = true)
            return true
        }

        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (error: SecurityException) {
            errorMessage = "Android could not save access to the selected folder."
            emitState(includeArtwork = true)
            return true
        }

        folderUri = uri
        preferences.edit().putString(KEY_FOLDER_URI, uri.toString()).apply()
        tracks = emptyList()
        currentIndex = -1
        folderName = null
        hasScanned = false
        errorMessage = null
        clearCurrentTrack()
        startScan(uri)
        return true
    }

    fun dispose() {
        releasePlayer()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        spectrumEventChannel.setStreamHandler(null)
        eventSink = null
        spectrumEventSink = null
        visualizerPermissionResult = null
        ioExecutor.shutdownNow()
    }

    private fun openFolderPicker(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }

        try {
            activity.startActivityForResult(intent, FOLDER_REQUEST_CODE)
            result.success(null)
        } catch (error: android.content.ActivityNotFoundException) {
            result.error("folder_picker_unavailable", "No folder picker is available.", null)
        }
    }

    private fun ensureScanned() {
        val uri = folderUri ?: return
        if (!isScanning && !hasScanned) startScan(uri)
    }

    private fun startScan(uri: Uri) {
        if (isScanning) {
            scanGeneration++
        }
        val generation = ++scanGeneration
        isScanning = true
        hasScanned = false
        errorMessage = null
        emitState(includeArtwork = true)

        ioExecutor.execute {
            try {
                val foundTracks = scanTree(uri)
                val foundFolderName = readFolderName(uri)
                mainHandler.post {
                    if (generation != scanGeneration) return@post
                    isScanning = false
                    hasScanned = true
                    tracks = foundTracks
                    folderName = foundFolderName
                    errorMessage = null
                    if (tracks.isEmpty()) {
                        currentIndex = -1
                        clearCurrentTrack()
                    } else {
                        selectTrack(tracks.indices.first, autoplay = false)
                    }
                    emitState(includeArtwork = true)
                }
            } catch (error: SecurityException) {
                mainHandler.post {
                    if (generation != scanGeneration) return@post
                    isScanning = false
                    hasScanned = true
                    errorMessage = "Folder access expired. Select the folder again."
                    emitState(includeArtwork = true)
                }
            } catch (error: IOException) {
                mainHandler.post {
                    if (generation != scanGeneration) return@post
                    isScanning = false
                    hasScanned = true
                    errorMessage = error.message ?: "Could not read the selected folder."
                    emitState(includeArtwork = true)
                }
            } catch (error: IllegalArgumentException) {
                mainHandler.post {
                    if (generation != scanGeneration) return@post
                    isScanning = false
                    hasScanned = true
                    errorMessage = error.message ?: "The selected folder could not be opened."
                    emitState(includeArtwork = true)
                }
            }
        }
    }

    @Throws(IOException::class)
    private fun scanTree(treeUri: Uri): List<AudioTrack> {
        val documents = activity.contentResolver
        val folders = ArrayDeque<String>()
        val visitedFolders = HashSet<String>()
        val foundTracks = mutableListOf<AudioTrack>()
        folders.add(DocumentsContract.getTreeDocumentId(treeUri))

        while (folders.isNotEmpty()) {
            val documentId = folders.removeFirst()
            if (!visitedFolders.add(documentId)) continue

            val childrenUri =
                DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, documentId)
            val projection = arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE
            )
            val cursor = documents.query(childrenUri, projection, null, null, null)
                ?: throw IOException("The selected folder could not be read.")

            cursor.use {
                val idColumn = it.getColumnIndexOrThrow(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID
                )
                val nameColumn = it.getColumnIndexOrThrow(
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME
                )
                val mimeColumn = it.getColumnIndexOrThrow(
                    DocumentsContract.Document.COLUMN_MIME_TYPE
                )

                while (it.moveToNext()) {
                    val childId = it.getString(idColumn) ?: continue
                    val name = it.getString(nameColumn) ?: continue
                    val mimeType = it.getString(mimeColumn)

                    if (mimeType == DocumentsContract.Document.MIME_TYPE_DIR) {
                        folders.add(childId)
                    } else if (name.lowercase(Locale.ROOT).endsWith(".mp3")) {
                        val fileUri =
                            DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                        foundTracks.add(AudioTrack(fileUri.toString(), name))
                    }
                }
            }
        }

        return foundTracks.sortedBy { it.fileName.lowercase(Locale.ROOT) }
    }

    private fun readFolderName(treeUri: Uri): String? {
        val documentId = DocumentsContract.getTreeDocumentId(treeUri)
        val documentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
        val cursor = activity.contentResolver.query(
            documentUri,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null
        ) ?: return null

        cursor.use {
            if (!it.moveToFirst()) return null
            val column = it.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            return if (column < 0) null else it.getString(column)
        }
    }

    private fun selectTrack(index: Int, autoplay: Boolean) {
        if (index !in tracks.indices) return

        selectionGeneration++
        val generation = selectionGeneration
        releasePlayer()
        currentIndex = index
        currentTitle = tracks[index].fileName.substringBeforeLast('.', tracks[index].fileName)
        currentArtist = null
        currentAlbum = null
        metadataError = null
        artwork = null
        durationMs = 0L
        positionMs = 0L
        errorMessage = null
        emitState(includeArtwork = true)
        loadTrackTags(index, generation)
        if (autoplay) startPlayer(index)
    }

    private fun loadTrackTags(index: Int, generation: Int) {
        val track = tracks.getOrNull(index) ?: return
        ioExecutor.execute {
            val tags = readTrackTags(track)
            mainHandler.post {
                if (generation != selectionGeneration || index != currentIndex) return@post
                currentTitle = tags.title
                currentArtist = tags.artist
                currentAlbum = tags.album
                durationMs = maxOf(durationMs, tags.durationMs)
                artwork = tags.artwork
                metadataError = tags.error
                emitState(includeArtwork = true)
            }
        }
    }

    private fun readTrackTags(track: AudioTrack): TrackTags {
        val fallbackTitle = track.fileName.substringBeforeLast('.', track.fileName)
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, Uri.parse(track.uri))
            val title = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_TITLE
            )?.takeIf { it.isNotBlank() } ?: fallbackTitle
            val artist = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_ARTIST
            )?.takeIf { it.isNotBlank() }
            val album = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_ALBUM
            )?.takeIf { it.isNotBlank() }
            val duration = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 0L
            TrackTags(title, artist, album, duration, resizeArtwork(retriever.embeddedPicture), null)
        } catch (error: IllegalArgumentException) {
            TrackTags(fallbackTitle, null, null, 0L, null, error.message)
        } catch (error: SecurityException) {
            TrackTags(fallbackTitle, null, null, 0L, null, error.message)
        } finally {
            retriever.release()
        }
    }

    private fun resizeArtwork(imageData: ByteArray?): ByteArray? {
        if (imageData == null) return null
        val decoded = BitmapFactory.decodeByteArray(imageData, 0, imageData.size) ?: return null
        val size = 512
        val scale = minOf(1f, size.toFloat() / maxOf(decoded.width, decoded.height))
        val resized = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                decoded,
                (decoded.width * scale).toInt().coerceAtLeast(1),
                (decoded.height * scale).toInt().coerceAtLeast(1),
                true
            )
        } else {
            decoded
        }

        val output = ByteArrayOutputStream()
        resized.compress(Bitmap.CompressFormat.JPEG, 85, output)
        if (resized !== decoded) resized.recycle()
        decoded.recycle()
        return output.toByteArray()
    }

    private fun playPause(result: MethodChannel.Result) {
        if (currentIndex !in tracks.indices) {
            result.error("no_track", "Select an MP3 folder containing audio first.", null)
            return
        }

        val currentPlayer = player
        when {
            isPreparing -> result.success(null)
            isPrepared && currentPlayer != null && isPlaying -> {
                currentPlayer.pause()
                isPlaying = false
                positionMs = currentPlayer.currentPosition.toLong()
                mainHandler.removeCallbacks(progressRunnable)
                emitState(includeArtwork = false)
                result.success(null)
            }
            isPrepared && currentPlayer != null -> {
                currentPlayer.start()
                isPlaying = true
                startProgressUpdates()
                emitState(includeArtwork = false)
                result.success(null)
            }
            else -> {
                startPlayer(currentIndex)
                result.success(null)
            }
        }
    }

    private fun startPlayer(index: Int) {
        val track = tracks.getOrNull(index) ?: return
        releasePlayer()
        currentIndex = index
        positionMs = 0L
        isPreparing = true
        errorMessage = null

        val newPlayer = MediaPlayer()
        player = newPlayer
        newPlayer.setOnPreparedListener { preparedPlayer ->
            if (player !== preparedPlayer) return@setOnPreparedListener
            isPreparing = false
            isPrepared = true
            durationMs = maxOf(durationMs, preparedPlayer.duration.toLong())
            if (visualizerPermissionGranted) attachVisualizer(preparedPlayer)
            preparedPlayer.start()
            isPlaying = true
            startProgressUpdates()
            emitState(includeArtwork = false)
        }
        newPlayer.setOnCompletionListener { completedPlayer ->
            if (player !== completedPlayer) return@setOnCompletionListener
            isPlaying = false
            positionMs = durationMs
            val nextIndex = nextIndex()
            if (nextIndex >= 0) {
                selectTrack(nextIndex, autoplay = true)
            } else {
                emitState(includeArtwork = false)
            }
        }
        newPlayer.setOnErrorListener { failedPlayer, what, extra ->
            if (player === failedPlayer) {
                errorMessage = "Could not play this MP3 (error $what/$extra)."
                releasePlayer()
                emitState(includeArtwork = false)
            }
            true
        }

        try {
            newPlayer.setDataSource(context, Uri.parse(track.uri))
            newPlayer.prepareAsync()
            emitState(includeArtwork = false)
        } catch (error: IOException) {
            failToPlay(error.message ?: "Could not open this MP3.")
        } catch (error: IllegalArgumentException) {
            failToPlay(error.message ?: "This MP3 file could not be opened.")
        } catch (error: SecurityException) {
            failToPlay("Folder access expired. Select the folder again.")
        }
    }

    private fun failToPlay(message: String) {
        errorMessage = message
        releasePlayer()
        emitState(includeArtwork = false)
    }

    private fun refreshVisualizerPermission() {
        val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        val wasGranted = visualizerPermissionGranted
        if (visualizerPermissionGranted && !granted) releaseVisualizer()
        visualizerPermissionGranted = granted
        if (!wasGranted && granted && isPrepared) player?.let(::attachVisualizer)
    }

    private fun skipNext() {
        val index = nextIndex()
        if (index >= 0) selectTrack(index, autoplay = true)
    }

    private fun skipPrevious() {
        if (currentIndex !in tracks.indices) return
        if (isPrepared && positionMs > PREVIOUS_RESTART_MS) {
            player?.seekTo(0)
            positionMs = 0L
            emitState(includeArtwork = false)
            return
        }

        val previousIndex = when {
            shuffleEnabled && tracks.size > 1 -> randomIndexExcept(currentIndex)
            currentIndex > 0 -> currentIndex - 1
            repeatEnabled && tracks.isNotEmpty() -> tracks.lastIndex
            else -> currentIndex
        }
        selectTrack(previousIndex, autoplay = true)
    }

    private fun nextIndex(): Int {
        if (tracks.isEmpty() || currentIndex !in tracks.indices) return -1
        if (shuffleEnabled && tracks.size > 1) return randomIndexExcept(currentIndex)
        if (currentIndex < tracks.lastIndex) return currentIndex + 1
        return if (repeatEnabled) 0 else -1
    }

    private fun randomIndexExcept(index: Int): Int {
        if (tracks.size <= 1) return index
        return tracks.indices.filterNot { it == index }.random()
    }

    private fun startProgressUpdates() {
        mainHandler.removeCallbacks(progressRunnable)
        mainHandler.postDelayed(progressRunnable, PROGRESS_INTERVAL_MS)
    }

    private fun clearCurrentTrack() {
        selectionGeneration++
        releasePlayer()
        currentTitle = null
        currentArtist = null
        currentAlbum = null
        metadataError = null
        artwork = null
        durationMs = 0L
        positionMs = 0L
    }

    private fun releasePlayer() {
        mainHandler.removeCallbacks(progressRunnable)
        releaseVisualizer()
        player?.release()
        player = null
        isPreparing = false
        isPrepared = false
        isPlaying = false
    }

    private fun snapshot(includeArtwork: Boolean): Map<String, Any?> {
        val status = when {
            errorMessage != null -> "error"
            folderUri == null -> "folderRequired"
            isScanning -> "scanning"
            tracks.isEmpty() -> "empty"
            isPlaying -> "playing"
            else -> "ready"
        }
        val state = mutableMapOf<String, Any?>(
            "status" to status,
            "folderName" to folderName,
            "tracks" to tracks.mapIndexed { index, track ->
                mapOf("index" to index, "name" to track.fileName)
            },
            "currentIndex" to currentIndex,
            "isPreparing" to isPreparing,
            "isPlaying" to isPlaying,
            "shuffle" to shuffleEnabled,
            "repeat" to repeatEnabled,
            "title" to currentTitle,
            "artist" to currentArtist,
            "album" to currentAlbum,
            "metadataError" to metadataError,
            "visualizerPermissionGranted" to visualizerPermissionGranted,
            "visualizerError" to visualizerError,
            "durationMs" to durationMs,
            "positionMs" to positionMs,
            "error" to errorMessage
        )
        if (includeArtwork) state["artwork"] = artwork
        return state
    }

    private fun emitState(includeArtwork: Boolean) {
        eventSink?.success(snapshot(includeArtwork))
    }

    private fun requestVisualizerPermission(result: MethodChannel.Result) {
        refreshVisualizerPermission()
        if (visualizerPermissionGranted) {
            visualizerPermissionGranted = true
            visualizerError = null
            if (isPrepared && visualizer == null) player?.let(::attachVisualizer)
            emitState(includeArtwork = false)
            result.success(true)
            return
        }

        if (visualizerPermissionResult != null) {
            result.error(
                "permission_pending",
                "An audio permission request is already active.",
                null,
            )
            return
        }
        visualizerPermissionResult = result
        try {
            activity.requestPermissions(
                arrayOf(Manifest.permission.RECORD_AUDIO),
                VISUALIZER_PERMISSION_REQUEST_CODE,
            )
        } catch (error: SecurityException) {
            visualizerPermissionResult = null
            result.error("permission_request_failed", error.message, null)
        }
    }

    private fun attachVisualizer(preparedPlayer: MediaPlayer) {
        releaseVisualizer()
        if (!visualizerPermissionGranted) return

        try {
            val effect = Visualizer(preparedPlayer.audioSessionId)
            if (effect.setCaptureSize(Visualizer.getCaptureSizeRange().last()) !=
                Visualizer.SUCCESS
            ) {
                effect.release()
                throw IllegalStateException("Android rejected the spectrum capture size.")
            }
            if (effect.setScalingMode(Visualizer.SCALING_MODE_NORMALIZED) !=
                Visualizer.SUCCESS
            ) {
                effect.release()
                throw IllegalStateException("Android rejected the spectrum scaling mode.")
            }
            if (effect.setDataCaptureListener(
                object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        effect: Visualizer?,
                        waveform: ByteArray?,
                        samplingRate: Int,
                    ) = Unit

                    override fun onFftDataCapture(
                        effect: Visualizer?,
                        fft: ByteArray?,
                        samplingRate: Int,
                    ) {
                        if (fft == null) return
                        val levels = calculateSpectrum(fft, samplingRate)
                        mainHandler.post {
                            if (visualizer !== effect) return@post
                            spectrumBands = levels
                            spectrumEventSink?.success(levels)
                        }
                    }
                },
                minOf(
                    SPECTRUM_CAPTURE_RATE_MILLIHZ,
                    Visualizer.getMaxCaptureRate(),
                ),
                false,
                true,
            ) != Visualizer.SUCCESS) {
                effect.release()
                throw IllegalStateException("Android could not attach the spectrum listener.")
            }
            visualizer = effect
            if (effect.setEnabled(true) != Visualizer.SUCCESS) {
                visualizer = null
                effect.release()
                throw IllegalStateException("Android could not start audio spectrum capture.")
            }
            visualizerError = null
        } catch (error: SecurityException) {
            visualizerError = error.message ?: "Audio spectrum permission was denied."
        } catch (error: RuntimeException) {
            visualizerError =
                error.message ?: "This device does not support audio spectrum capture."
        }
        emitState(includeArtwork = false)
    }

    private fun releaseVisualizer() {
        val effect = visualizer
        visualizer = null
        if (effect != null) {
            try {
                effect.setEnabled(false)
                effect.release()
            } catch (error: IllegalStateException) {
                visualizerError = error.message ?: "Could not stop audio spectrum capture."
            }
        }
        spectrumBands = List(SPECTRUM_BAND_COUNT) { 0.0 }
        mainHandler.post { spectrumEventSink?.success(spectrumBands) }
    }

    private fun calculateSpectrum(fft: ByteArray, samplingRateMilliHz: Int): List<Double> {
        val sampleRateHz = samplingRateMilliHz / 1000.0
        val maximumFrequency = minOf(SPECTRUM_MAX_FREQUENCY_HZ, sampleRateHz / 2)
        if (fft.size < 4 || maximumFrequency <= SPECTRUM_MIN_FREQUENCY_HZ) {
            return List(SPECTRUM_BAND_COUNT) { 0.0 }
        }

        val binCount = fft.size / 2
        val binWidthHz = sampleRateHz / fft.size
        val frequencyRatio =
            (maximumFrequency / SPECTRUM_MIN_FREQUENCY_HZ).pow(1.0 / SPECTRUM_BAND_COUNT)
        return List(SPECTRUM_BAND_COUNT) { index ->
            val lowFrequency = SPECTRUM_MIN_FREQUENCY_HZ * frequencyRatio.pow(index)
            val highFrequency = SPECTRUM_MIN_FREQUENCY_HZ * frequencyRatio.pow(index + 1)
            val firstBin = floor(lowFrequency / binWidthHz)
                .toInt()
                .coerceIn(1, binCount - 1)
            val lastBin = ceil(highFrequency / binWidthHz)
                .toInt()
                .coerceIn(firstBin, binCount - 1)
            var energy = 0.0
            var count = 0
            for (bin in firstBin..lastBin) {
                val real = fft[bin * 2].toInt()
                val imaginary = fft[bin * 2 + 1].toInt()
                energy += real * real + imaginary * imaginary
                count++
            }
            val magnitude = sqrt(energy / count.coerceAtLeast(1))
            val decibels = 20 * log10((magnitude + 1) / 128.0)
            val rawLevel = ((decibels + 48) / 48).coerceIn(0.0, 1.0)
            val previous = spectrumBands.getOrNull(index) ?: 0.0
            if (rawLevel > previous) previous * 0.35 + rawLevel * 0.65
            else previous * 0.78 + rawLevel * 0.22
        }
    }

    private companion object {
        const val METHOD_CHANNEL = "id.omahama.retrohu_no_map/local_mp3"
        const val EVENT_CHANNEL = "id.omahama.retrohu_no_map/local_mp3/events"
        const val SPECTRUM_EVENT_CHANNEL =
            "id.omahama.retrohu_no_map/local_mp3/spectrum"
        const val PREFERENCES_NAME = "retrohu_local_mp3"
        const val KEY_FOLDER_URI = "selected_tree_uri"
        const val FOLDER_REQUEST_CODE = 0x4D50
        const val VISUALIZER_PERMISSION_REQUEST_CODE = 0x4D51
        const val PROGRESS_INTERVAL_MS = 1000L
        const val PREVIOUS_RESTART_MS = 3000L
        const val SPECTRUM_BAND_COUNT = 16
        const val SPECTRUM_CAPTURE_RATE_MILLIHZ = 12_000
        const val SPECTRUM_MIN_FREQUENCY_HZ = 35.0
        const val SPECTRUM_MAX_FREQUENCY_HZ = 16000.0
    }
}
