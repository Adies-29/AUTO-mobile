package com.example.auto

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.auto.obd/wifi_socket"
        private const val DEFAULT_CONNECT_TIMEOUT_MS = 5000
        private const val DEFAULT_COMMAND_TIMEOUT_MS = 2000
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val socketLock = Any()

    private var socket: Socket? = null
    private var inputStream: InputStream? = null
    private var outputStream: OutputStream? = null
    private var activeNetworkCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connect" -> {
                        val host = call.argument<String>("host")
                        val port = call.argument<Int>("port")
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: DEFAULT_CONNECT_TIMEOUT_MS

                        if (host.isNullOrBlank() || port == null) {
                            result.error("INVALID_ARGS", "host and port are required", null)
                            return@setMethodCallHandler
                        }

                        executor.execute {
                            handleConnect(host, port, timeoutMs, result)
                        }
                    }

                    "sendCommand" -> {
                        val command = call.argument<String>("command")
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: DEFAULT_COMMAND_TIMEOUT_MS

                        if (command.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "command is required", null)
                            return@setMethodCallHandler
                        }

                        executor.execute {
                            handleSendCommand(command, timeoutMs, result)
                        }
                    }

                    "disconnect" -> {
                        executor.execute {
                            synchronized(socketLock) {
                                closeSocketQuietly()
                            }
                            postSuccess(result, true)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun handleConnect(
        host: String,
        port: Int,
        timeoutMs: Int,
        result: MethodChannel.Result,
    ) {
        synchronized(socketLock) {
            closeSocketQuietly()

            val connectivityManager =
                getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            if (connectivityManager == null) {
                postError(result, "UNAVAILABLE", "ConnectivityManager tidak tersedia", null)
                return
            }

            val wifiNetwork = findWifiNetwork(connectivityManager, minOf(timeoutMs, 2500))
            if (wifiNetwork == null) {
                postError(
                    result,
                    "NO_WIFI_NETWORK",
                    "Jaringan Wi-Fi tidak ditemukan. Pastikan HP terhubung ke Wi-Fi adapter OBD-II.",
                    null,
                )
                return
            }

            try {
                val createdSocket = wifiNetwork.socketFactory.createSocket()
                createdSocket.tcpNoDelay = true
                createdSocket.connect(InetSocketAddress(host, port), timeoutMs)
                createdSocket.soTimeout = timeoutMs

                socket = createdSocket
                inputStream = createdSocket.getInputStream()
                outputStream = createdSocket.getOutputStream()

                postSuccess(result, true)
            } catch (e: SocketTimeoutException) {
                closeSocketQuietly()
                postError(
                    result,
                    "CONNECT_TIMEOUT",
                    "Timeout menghubungkan ke $host:$port via Wi-Fi OBD (${e.message})",
                    null,
                )
            } catch (e: IOException) {
                closeSocketQuietly()
                postError(
                    result,
                    "CONNECT_FAILED",
                    "Gagal membuka socket ke $host:$port via Wi-Fi OBD: ${e.message}",
                    null,
                )
            } catch (e: Exception) {
                closeSocketQuietly()
                postError(
                    result,
                    "CONNECT_ERROR",
                    "Kesalahan tidak terduga saat koneksi Wi-Fi OBD: ${e.message}",
                    null,
                )
            }
        }
    }

    private fun handleSendCommand(
        command: String,
        timeoutMs: Int,
        result: MethodChannel.Result,
    ) {
        synchronized(socketLock) {
            val currentSocket = socket
            val ins = inputStream
            val outs = outputStream

            if (currentSocket == null || currentSocket.isClosed || !currentSocket.isConnected || ins == null || outs == null) {
                postError(result, "NOT_CONNECTED", "Socket Wi-Fi OBD belum terhubung", null)
                return
            }

            try {
                currentSocket.soTimeout = timeoutMs

                // Drain stray unread bytes before sending the next half-duplex command
                while (ins.available() > 0) {
                    ins.read()
                }

                val payload = command.trimEnd('\r', '\n') + "\r"
                outs.write(payload.toByteArray(Charsets.US_ASCII))
                outs.flush()

                val buffer = StringBuilder()
                val deadline = System.currentTimeMillis() + timeoutMs

                while (System.currentTimeMillis() < deadline) {
                    val remaining = (deadline - System.currentTimeMillis()).toInt().coerceAtLeast(1)
                    currentSocket.soTimeout = remaining
                    val byteRead = ins.read()
                    if (byteRead == -1) {
                        closeSocketQuietly()
                        postError(
                            result,
                            "DISCONNECTED",
                            "Koneksi TCP ke adapter OBD-II terputus",
                            buffer.toString(),
                        )
                        return
                    }

                    val ch = byteRead.toChar()
                    buffer.append(ch)
                    if (ch == '>') {
                        postSuccess(result, buffer.toString())
                        return
                    }
                }

                postError(
                    result,
                    "TIMEOUT",
                    "Timeout menunggu prompt '>' untuk perintah $command",
                    buffer.toString(),
                )
            } catch (e: SocketTimeoutException) {
                postError(
                    result,
                    "TIMEOUT",
                    "Read timeout pada perintah $command (${e.message})",
                    null,
                )
            } catch (e: IOException) {
                closeSocketQuietly()
                postError(
                    result,
                    "IO_ERROR",
                    "Gagal berkomunikasi dengan adapter OBD-II: ${e.message}",
                    null,
                )
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun findWifiNetwork(
        connectivityManager: ConnectivityManager,
        waitTimeoutMs: Int,
    ): Network? {
        for (network in connectivityManager.allNetworks) {
            val capabilities = connectivityManager.getNetworkCapabilities(network)
            if (capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true) {
                return network
            }
        }

        // Fallback via requestNetwork without NET_CAPABILITY_INTERNET so no-internet Wi-Fi is matched
        val latch = CountDownLatch(1)
        var resolvedNetwork: Network? = null
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .build()

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                resolvedNetwork = network
                latch.countDown()
            }

            override fun onUnavailable() {
                latch.countDown()
            }
        }

        return try {
            connectivityManager.requestNetwork(request, callback)
            activeNetworkCallback = callback
            latch.await(waitTimeoutMs.toLong(), TimeUnit.MILLISECONDS)
            resolvedNetwork
        } catch (_: Exception) {
            null
        }
    }

    private fun closeSocketQuietly() {
        try {
            inputStream?.close()
        } catch (_: Exception) {
        }
        try {
            outputStream?.close()
        } catch (_: Exception) {
        }
        try {
            socket?.close()
        } catch (_: Exception) {
        }
        inputStream = null
        outputStream = null
        socket = null

        val cb = activeNetworkCallback
        if (cb != null) {
            try {
                val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                cm?.unregisterNetworkCallback(cb)
            } catch (_: Exception) {
            }
            activeNetworkCallback = null
        }
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun postError(
        result: MethodChannel.Result,
        code: String,
        message: String,
        details: Any?,
    ) {
        mainHandler.post { result.error(code, message, details) }
    }

    override fun onDestroy() {
        synchronized(socketLock) {
            closeSocketQuietly()
        }
        executor.shutdownNow()
        super.onDestroy()
    }
}
