package com.aranestech.isp_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class ThermalPrinterHelper(private val activity: Activity) {
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermAction: (() -> Unit)? = null
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingLogoResult: MethodChannel.Result? = null

    companion object {
        const val REQ_BT_CONNECT = 7421
        const val REQ_PICK_LOGO = 7422
    }

    fun pickLogoImage(result: MethodChannel.Result) {
        pendingLogoResult = result
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "image/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(Intent.createChooser(intent, "Select SOA Logo"), REQ_PICK_LOGO)
        } catch (e: Exception) {
            pendingLogoResult = null
            result.error("PICK_FAILED", e.message ?: "Hindi mabuksan ang gallery.", null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_LOGO) return false
        val res = pendingLogoResult
        pendingLogoResult = null
        if (res == null) return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            res.success(null)
            return true
        }
        executor.execute {
            try {
                val bytes = activity.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    ?: throw IllegalStateException("Hindi mabasa ang napiling image.")
                val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    ?: throw IllegalStateException("Invalid na image file.")
                val maxSide = 256
                val w = decoded.width
                val h = decoded.height
                val scale = if (w > h) maxSide.toFloat() / w else maxSide.toFloat() / h
                val scaled = if (scale < 1f) {
                    Bitmap.createScaledBitmap(
                        decoded,
                        (w * scale).toInt().coerceAtLeast(1),
                        (h * scale).toInt().coerceAtLeast(1),
                        true
                    )
                } else {
                    decoded
                }
                val pngOut = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.PNG, 95, pngOut)
                var finalBytes = pngOut.toByteArray()
                var mime = "image/png"
                if (finalBytes.size > 160 * 1024) {
                    val jpgOut = ByteArrayOutputStream()
                    scaled.compress(Bitmap.CompressFormat.JPEG, 85, jpgOut)
                    finalBytes = jpgOut.toByteArray()
                    mime = "image/jpeg"
                }
                if (scaled != decoded) scaled.recycle()
                decoded.recycle()
                val b64 = Base64.encodeToString(finalBytes, Base64.NO_WRAP)
                mainHandler.post { res.success("data:$mime;base64,$b64") }
            } catch (e: Exception) {
                mainHandler.post {
                    res.error("LOGO_ERROR", e.message ?: "Hindi ma-process ang logo.", null)
                }
            }
        }
        return true
    }

    fun handleRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQ_BT_CONNECT) return false
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        val action = pendingPermAction
        val res = pendingPermResult
        pendingPermAction = null
        pendingPermResult = null
        if (granted && action != null) {
            action()
        } else {
            res?.error("BT_PERMISSION_DENIED", "Kailangan ng Bluetooth permission para mag-print.", null)
        }
        return true
    }

    private fun withBluetoothPermission(result: MethodChannel.Result, action: () -> Unit) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val status = ContextCompat.checkSelfPermission(activity, Manifest.permission.BLUETOOTH_CONNECT)
            if (status != PackageManager.PERMISSION_GRANTED) {
                pendingPermAction = action
                pendingPermResult = result
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.BLUETOOTH_CONNECT),
                    REQ_BT_CONNECT
                )
                return
            }
        }
        action()
    }

    @SuppressLint("MissingPermission")
    fun getPairedPrinters(result: MethodChannel.Result) {
        withBluetoothPermission(result) {
            try {
                val mgr = activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
                val adapter = mgr?.adapter
                if (adapter == null) {
                    result.error("BT_UNAVAILABLE", "Walang Bluetooth sa device na ito.", null)
                    return@withBluetoothPermission
                }
                if (!adapter.isEnabled) {
                    result.error("BT_OFF", "I-ON muna ang Bluetooth at i-pair ang thermal printer.", null)
                    return@withBluetoothPermission
                }
                val list = adapter.bondedDevices
                    .map { d ->
                        mapOf(
                            "name" to (d.name ?: "Unknown Printer"),
                            "address" to (d.address ?: "")
                        )
                    }
                    .filter { it["address"]?.isNotEmpty() == true }
                    .sortedBy { it["name"] }
                result.success(list)
            } catch (e: Exception) {
                result.error("BT_ERROR", e.message ?: "Hindi mabasa ang paired printers.", null)
            }
        }
    }

    @SuppressLint("MissingPermission")
    fun printEscPosText(address: String, lines: List<Map<String, Any?>>, result: MethodChannel.Result) {
        withBluetoothPermission(result) {
            executor.execute {
                var socket: BluetoothSocket? = null
                try {
                    val bytes = buildEscPosTextBytes(lines)
                    socket = openSppSocket(address)
                    val out = socket.outputStream
                    out.write(bytes)
                    out.flush()
                    Thread.sleep(250)
                    mainHandler.post { result.success(true) }
                } catch (e: Exception) {
                    mainHandler.post {
                        result.error("PRINT_FAILED", e.message ?: "Hindi maka-print sa Bluetooth printer.", null)
                    }
                } finally {
                    try { socket?.close() } catch (_: Exception) {}
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    fun printEscPosImage(address: String, pngBytes: ByteArray, result: MethodChannel.Result) {
        withBluetoothPermission(result) {
            executor.execute {
                var socket: BluetoothSocket? = null
                try {
                    val decoded = BitmapFactory.decodeByteArray(pngBytes, 0, pngBytes.size)
                        ?: throw IllegalArgumentException("Hindi mabasa ang 58mm thermal image.")
                    val targetW = 384
                    val targetH = ((decoded.height.toFloat() / decoded.width.toFloat()) * targetW)
                        .toInt()
                        .coerceAtLeast(1)
                    val scaled = Bitmap.createScaledBitmap(decoded, targetW, targetH, true)
                    val raster = bitmapToEscPosRaster(scaled)
                    if (scaled != decoded) scaled.recycle()
                    decoded.recycle()

                    socket = openSppSocket(address)
                    val out = socket.outputStream
                    out.write(raster)
                    out.flush()
                    Thread.sleep(350)
                    mainHandler.post { result.success(true) }
                } catch (e: Exception) {
                    mainHandler.post {
                        result.error("PRINT_FAILED", e.message ?: "Hindi maka-print ng image sa Bluetooth printer.", null)
                    }
                } finally {
                    try { socket?.close() } catch (_: Exception) {}
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun openSppSocket(address: String): BluetoothSocket {
        val mgr = activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        val adapter = mgr?.adapter ?: throw IllegalStateException("Walang Bluetooth sa device na ito.")
        if (!adapter.isEnabled) {
            throw IllegalStateException("I-ON muna ang Bluetooth.")
        }
        try { adapter.cancelDiscovery() } catch (_: Exception) {}
        val device = adapter.getRemoteDevice(address)
        val socket = device.createRfcommSocketToServiceRecord(sppUuid)
        socket.connect()
        return socket
    }

    private fun buildEscPosTextBytes(lines: List<Map<String, Any?>>): ByteArray {
        val buf = ByteArrayOutputStream()
        // ESC @ Initialize printer
        buf.write(byteArrayOf(0x1B, 0x40))
        for (item in lines) {
            val rawText = (item["text"] as? String ?: "")
                .replace("₱", "PHP ")
                .replace("—", "-")
                .replace("–", "-")
                .replace("·", ".")
                .replace("“", "\"")
                .replace("”", "\"")
                .replace("’", "'")
            val safe = rawText.replace(Regex("[^\\x20-\\x7E]"), "")
            val align = when (item["align"] as? String) {
                "center" -> 1
                "right" -> 2
                else -> 0
            }
            val bold = item["bold"] as? Boolean ?: false
            val doubleH = item["doubleHeight"] as? Boolean ?: false

            // ESC a n (align)
            buf.write(byteArrayOf(0x1B, 0x61, align.toByte()))
            // ESC E n (bold)
            buf.write(byteArrayOf(0x1B, 0x45, if (bold) 1 else 0))
            // GS ! n (size: double height)
            buf.write(byteArrayOf(0x1D, 0x21, if (doubleH) 0x01 else 0x00))
            buf.write((safe + "\n").toByteArray(Charsets.US_ASCII))
        }
        // Reset styles & feed 4 lines
        buf.write(byteArrayOf(0x1D, 0x21, 0x00))
        buf.write(byteArrayOf(0x1B, 0x45, 0x00))
        buf.write(byteArrayOf(0x1B, 0x61, 0x00))
        buf.write(byteArrayOf(0x1B, 0x64, 0x04))
        // Partial cut (ignored gracefully by printers without cutter)
        buf.write(byteArrayOf(0x1D, 0x56, 0x42, 0x00))
        return buf.toByteArray()
    }

    private fun bitmapToEscPosRaster(bitmap: Bitmap): ByteArray {
        val w = bitmap.width
        val h = bitmap.height
        val widthBytes = (w + 7) / 8
        val buf = ByteArrayOutputStream()
        buf.write(byteArrayOf(0x1B, 0x40)) // ESC @
        // GS v 0 0 xL xH yL yH
        buf.write(byteArrayOf(0x1D, 0x76, 0x30, 0x00))
        buf.write(byteArrayOf((widthBytes and 0xFF).toByte(), ((widthBytes shr 8) and 0xFF).toByte()))
        buf.write(byteArrayOf((h and 0xFF).toByte(), ((h shr 8) and 0xFF).toByte()))

        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
        for (y in 0 until h) {
            for (bx in 0 until widthBytes) {
                var b = 0
                for (bit in 0 until 8) {
                    val x = bx * 8 + bit
                    if (x < w) {
                        val c = pixels[y * w + x]
                        val a = Color.alpha(c)
                        val r = Color.red(c)
                        val g = Color.green(c)
                        val bl = Color.blue(c)
                        val lum = (0.299 * r + 0.587 * g + 0.114 * bl)
                        val isBlack = a > 128 && lum < 170.0
                        if (isBlack) b = b or (1 shl (7 - bit))
                    }
                }
                buf.write(b)
            }
        }
        buf.write(byteArrayOf(0x1B, 0x64, 0x04))
        buf.write(byteArrayOf(0x1D, 0x56, 0x42, 0x00))
        return buf.toByteArray()
    }

    fun shareFileBytes(bytes: ByteArray, fileName: String, mimeType: String, title: String, result: MethodChannel.Result) {
        try {
            val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
            val dir = File(activity.cacheDir, "soa")
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, safeName)
            file.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileprovider", file)
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(sendIntent, title).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(chooser)
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_FAILED", e.message ?: "Hindi ma-share ang file.", null)
        }
    }
}
