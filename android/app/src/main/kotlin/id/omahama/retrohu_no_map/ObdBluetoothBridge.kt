package id.omahama.retrohu_no_map

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.net.SocketTimeoutException
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class ObdBluetoothBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val methodChannel = MethodChannel(messenger, "retrohu/obd_bluetooth")
    private val eventChannel = EventChannel(messenger, "retrohu/obd_telemetry")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker: ExecutorService = Executors.newSingleThreadExecutor()
    private val adapter: BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()
    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var eventSink: EventChannel.EventSink? = null
    private var permissionResult: MethodChannel.Result? = null
    private var permissionAction: (() -> Unit)? = null
    @Volatile private var connectionAttempt = 0
    @Volatile private var latestRpm: Double? = null
    @Volatile private var latestSpeed: Double? = null

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPairedDevices" -> withBluetoothPermissions(result) {
                getPairedDevices(result)
            }
            "openBluetoothSettings" -> {
                try {
                    activity.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(null)
                } catch (error: Exception) {
                    result.error("settings_unavailable", error.message, null)
                }
            }
            "requestBluetoothEnable" -> withBluetoothPermissions(result) {
                try {
                    val bluetoothAdapter = adapter
                    if (bluetoothAdapter == null) {
                        result.error(
                            "bluetooth_unavailable",
                            "No Bluetooth adapter is available.",
                            null,
                        )
                    } else if (bluetoothAdapter.isEnabled) {
                        result.success(null)
                    } else {
                        activity.startActivity(
                            Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE),
                        )
                        result.success(null)
                    }
                } catch (error: SecurityException) {
                    result.error(
                        "permission_denied",
                        "Bluetooth permission is required to enable Bluetooth.",
                        null,
                    )
                } catch (error: Exception) {
                    result.error("enable_request_failed", error.message, null)
                }
            }
            "connect" -> {
                val address = call.argument<String>("address")
                if (address.isNullOrBlank()) {
                    result.error("invalid_address", "A Bluetooth address is required.", null)
                } else {
                    withBluetoothPermissions(result, includeScan = true) {
                        connect(address, result)
                    }
                }
            }
            "disconnect" -> {
                disconnectSocket()
                emitState("disconnected")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun getPairedDevices(result: MethodChannel.Result) {
        try {
            val bluetoothAdapter = adapter
            result.success(
                mapOf(
                    "available" to (bluetoothAdapter != null),
                    "enabled" to (bluetoothAdapter?.isEnabled == true),
                    "devices" to (bluetoothAdapter?.bondedDevices
                        ?.map { device ->
                            mapOf(
                                "name" to (device.name ?: "Bluetooth device"),
                                "address" to device.address,
                            )
                        } ?: emptyList<Map<String, String>>()),
                ),
            )
        } catch (error: SecurityException) {
            result.error("permission_denied", "Bluetooth permission was denied.", null)
        }
    }

    private fun connect(address: String, result: MethodChannel.Result) {
        val bluetoothAdapter = adapter
        if (bluetoothAdapter == null) {
            result.error("bluetooth_unavailable", "No Bluetooth adapter is available.", null)
            return
        }

        val device = try {
            bluetoothAdapter.getRemoteDevice(address)
        } catch (error: IllegalArgumentException) {
            result.error("invalid_address", "The Bluetooth device address is invalid.", null)
            return
        } catch (error: SecurityException) {
            result.error("permission_denied", "Bluetooth permission was denied.", null)
            return
        }

        disconnectSocket()
        val attempt = connectionAttempt
        emitState("connecting", "Connecting to ${device.name ?: address}...")
        worker.execute {
            var activeSocket: BluetoothSocket? = null
            try {
                adapter?.cancelDiscovery()
                val secureSocket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                activeSocket = secureSocket
                socket = secureSocket
                val connectedSocket = try {
                    secureSocket.connect()
                    secureSocket
                } catch (secureError: IOException) {
                    closeQuietly(secureSocket)
                    if (connectionAttempt != attempt) return@execute
                    val insecureSocket =
                        device.createInsecureRfcommSocketToServiceRecord(SPP_UUID)
                    activeSocket = insecureSocket
                    socket = insecureSocket
                    try {
                        insecureSocket.connect()
                        insecureSocket
                    } catch (insecureError: Exception) {
                        closeQuietly(insecureSocket)
                        insecureError.addSuppressed(secureError)
                        throw insecureError
                    }
                }
                if (connectionAttempt != attempt || connectedSocket != socket) {
                    closeQuietly(connectedSocket)
                    return@execute
                }
                emitState("connecting", "Bluetooth connected; checking OBD-II adapter...")
                initializeObdAdapter(connectedSocket, attempt)
                if (connectionAttempt != attempt || connectedSocket != socket) {
                    closeQuietly(connectedSocket)
                    return@execute
                }
                emitState("connected", "OBD-II adapter ready: ${device.name ?: address}.")
                pollVehicleData(connectedSocket, attempt)
            } catch (error: Exception) {
                Log.w(TAG, "OBD-II Bluetooth connection failed", error)
                activeSocket?.let { closeQuietly(it) }
                if (connectionAttempt == attempt) {
                    closeSocket()
                    emitState(
                        "error",
                        error.message ?: "Could not connect to the OBD-II adapter.",
                    )
                }
            }
        }
        result.success(null)
    }

    private fun initializeObdAdapter(activeSocket: BluetoothSocket, attempt: Int) {
        val input = activeSocket.inputStream
        val output = activeSocket.outputStream
        listOf("ATZ", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP0").forEach { command ->
            if (connectionAttempt != attempt || activeSocket != socket) {
                throw IOException("OBD-II connection was cancelled.")
            }
            output.write("$command\r".toByteArray(Charsets.US_ASCII))
            output.flush()
            readResponse(
                input,
                if (command == "ATZ") RESET_RESPONSE_TIMEOUT_MS else RESPONSE_TIMEOUT_MS,
            )
        }

        output.write("0100\r".toByteArray(Charsets.US_ASCII))
        output.flush()
        val response = readResponse(input, INITIAL_QUERY_TIMEOUT_MS)
        if (!response.replace("\\s".toRegex(), "").uppercase().contains("4100")) {
            throw IOException(
                "Bluetooth connected, but the adapter did not answer OBD-II. " +
                    "Check that the adapter is seated and the vehicle ignition is on.",
            )
        }
    }

    private fun pollVehicleData(activeSocket: BluetoothSocket, attempt: Int) {
        var failed = false
        try {
            val input = activeSocket.inputStream
            val output = activeSocket.outputStream
            while (
                activeSocket.isConnected &&
                activeSocket == socket &&
                connectionAttempt == attempt
            ) {
                output.write("010C\r".toByteArray(Charsets.US_ASCII))
                output.flush()
                latestRpm = parseRpm(readResponse(input))

                output.write("010D\r".toByteArray(Charsets.US_ASCII))
                output.flush()
                latestSpeed = parseSpeed(readResponse(input))

                emitReadings()
                Thread.sleep(POLL_INTERVAL_MS)
            }
        } catch (error: IOException) {
            if (activeSocket == socket) {
                failed = true
                emitState("error", error.message ?: "Lost the OBD-II connection.")
            }
        } catch (error: InterruptedException) {
            Thread.currentThread().interrupt()
        } finally {
            if (activeSocket == socket) {
                closeSocket()
                if (!failed) emitState("disconnected")
            } else {
                closeQuietly(activeSocket)
            }
        }
    }

    private fun readResponse(
        input: java.io.InputStream,
        timeoutMs: Long = RESPONSE_TIMEOUT_MS,
    ): String {
        val response = StringBuilder()
        val deadline = SystemClock.elapsedRealtime() + timeoutMs
        while (SystemClock.elapsedRealtime() < deadline) {
            if (Thread.currentThread().isInterrupted) return response.toString()
            try {
                if (input.available() == 0) {
                    Thread.sleep(20)
                    continue
                }
                val byte = input.read()
                if (byte < 0 || byte.toChar() == '>') break
                response.append(byte.toChar())
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                break
            } catch (error: IOException) {
                if (error !is SocketTimeoutException) throw error
            }
        }
        return response.toString()
    }

    private fun parseRpm(response: String): Double? {
        val payload = response.replace("\\s".toRegex(), "").uppercase()
        val match = Regex("410C([0-9A-F]{4})").find(payload) ?: return null
        return match.groupValues[1].toInt(16) / 4.0
    }

    private fun parseSpeed(response: String): Double? {
        val payload = response.replace("\\s".toRegex(), "").uppercase()
        val match = Regex("410D([0-9A-F]{2})").find(payload) ?: return null
        return match.groupValues[1].toInt(16).toDouble()
    }

    private fun withBluetoothPermissions(
        result: MethodChannel.Result,
        includeScan: Boolean = false,
        action: () -> Unit,
    ) {
        val requiredPermissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (includeScan) {
                listOf(
                    Manifest.permission.BLUETOOTH_CONNECT,
                    Manifest.permission.BLUETOOTH_SCAN,
                )
            } else {
                listOf(Manifest.permission.BLUETOOTH_CONNECT)
            }
        } else {
            emptyList()
        }
        val missingPermissions = requiredPermissions.filter { permission ->
            activity.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED
        }
        if (missingPermissions.isEmpty()) {
            action()
            return
        }

        if (permissionResult != null) {
            result.error("permission_pending", "A Bluetooth permission request is already active.", null)
            return
        }
        permissionResult = result
        permissionAction = action
        activity.requestPermissions(
            missingPermissions.toTypedArray(),
            PERMISSION_REQUEST_CODE,
        )
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST_CODE) return
        val result = permissionResult
        val action = permissionAction
        permissionResult = null
        permissionAction = null
        if (result == null || action == null) return
        if (grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        ) {
            action()
        } else {
            result.error("permission_denied", "Bluetooth permission is required to connect.", null)
        }
    }

    private fun disconnectSocket() {
        connectionAttempt++
        val activeSocket = socket
        socket = null
        latestRpm = null
        latestSpeed = null
        if (activeSocket != null) closeQuietly(activeSocket)
    }

    private fun closeSocket() {
        val activeSocket = socket
        socket = null
        if (activeSocket != null) closeQuietly(activeSocket)
    }

    private fun closeQuietly(activeSocket: BluetoothSocket) {
        try {
            activeSocket.close()
        } catch (_: IOException) {
            Log.d(TAG, "Bluetooth socket already closed")
        }
    }

    private fun emitState(state: String, message: String? = null) {
        val event = mutableMapOf<String, Any?>("state" to state)
        if (message != null) event["message"] = message
        if (state == "disconnected" || state == "error") {
            event["rpm"] = null
            event["speedKmh"] = null
        }
        mainHandler.post { eventSink?.success(event) }
    }

    private fun emitReadings() {
        val event = mapOf(
            "state" to "connected",
            "rpm" to latestRpm,
            "speedKmh" to latestSpeed,
        )
        mainHandler.post { eventSink?.success(event) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        disconnectSocket()
        worker.shutdownNow()
    }

    companion object {
        private const val TAG = "ObdBluetoothBridge"
        private const val PERMISSION_REQUEST_CODE = 7312
        private const val POLL_INTERVAL_MS = 500L
        private const val RESPONSE_TIMEOUT_MS = 1200L
        private const val RESET_RESPONSE_TIMEOUT_MS = 3000L
        private const val INITIAL_QUERY_TIMEOUT_MS = 8000L
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }
}
