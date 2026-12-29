package com.aranestech.isp_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var appInfoChannel: MethodChannel? = null
    private var pendingAuthLink: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val initialLink = intent?.dataString
        if (initialLink != null && initialLink.startsWith("aranestechisp://")) {
            pendingAuthLink = initialLink
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.aranestech.isp_app/app_info")
        appInfoChannel = channel
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialAuthLink" -> {
                        val link = pendingAuthLink
                        pendingAuthLink = null
                        result.success(link)
                    }
                    "getVersion" -> {
                        try {
                            val info = packageManager.getPackageInfo(packageName, 0)
                            val buildNum = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                info.longVersionCode.toInt()
                            } else {
                                @Suppress("DEPRECATION")
                                info.versionCode
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (info.versionName ?: "1.0.0"),
                                    "buildNumber" to buildNum,
                                )
                            )
                        } catch (_: Exception) {
                            result.success(mapOf("versionName" to "1.0.0", "buildNumber" to 1))
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")?.trim()
                        if (url.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } catch (_: ActivityNotFoundException) {
                                result.success(false)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.aranestech.isp_app/navigation")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openGoogleMaps" -> {
                        val lat = call.argument<Double>("lat")
                        val lng = call.argument<Double>("lng")
                        val label = call.argument<String>("label") ?: ""
                        if (lat == null || lng == null) {
                            result.success(false)
                        } else {
                            result.success(launchGoogleMaps(lat, lng, label))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = intent.dataString
        if (link != null && link.startsWith("aranestechisp://")) {
            val ch = appInfoChannel
            if (ch != null) {
                ch.invokeMethod("onAuthLink", link)
            } else {
                pendingAuthLink = link
            }
        }
    }

    private fun launchGoogleMaps(lat: Double, lng: Double, label: String): Boolean {
        val navIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("google.navigation:q=$lat,$lng&mode=d")
        ).setPackage("com.google.android.apps.maps")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(navIntent)
            return true
        } catch (_: ActivityNotFoundException) {
            // Fall through to geo intent
        }

        val geoUri = if (label.isBlank()) {
            Uri.parse("geo:$lat,$lng?q=$lat,$lng")
        } else {
            Uri.parse("geo:$lat,$lng?q=$lat,$lng(${Uri.encode(label)})")
        }
        try {
            startActivity(Intent(Intent.ACTION_VIEW, geoUri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return true
        } catch (_: ActivityNotFoundException) {
            // Fall through to web directions
        }

        val webUri = Uri.parse(
            "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving"
        )
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, webUri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
