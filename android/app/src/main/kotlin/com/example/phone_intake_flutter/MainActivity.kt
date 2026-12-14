package com.example.phone_intake_flutter

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.Surface
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/**
 * Bridges the Dart updater to Android's package installer.
 *
 * Android never allows a silent self-update, so [installApk] only starts the
 * system installer after the APK signature has been checked against the
 * installed app. A mismatching signature would make the update impossible, so
 * it is reported before the user is asked for anything.
 */
class MainActivity : FlutterActivity() {

    private val channelName = "app.updater/installer"
    private val powerChannelName = "app.system/power"
    private val frameRateChannelName = "app.display/frame_rate"

    /** The engine surface; the frame-rate vote is attached to it. */
    private var flutterSurfaceView: FlutterSurfaceView? = null

    override fun onFlutterSurfaceViewCreated(flutterSurfaceView: FlutterSurfaceView) {
        super.onFlutterSurfaceViewCreated(flutterSurfaceView)
        this.flutterSurfaceView = flutterSurfaceView
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canRequestPackageInstalls" -> result.success(canRequestPackageInstalls())
                    "openInstallPermissionSettings" -> {
                        try {
                            openInstallPermissionSettings()
                            result.success(null)
                        } catch (error: IllegalStateException) {
                            // No resolver matched on this firmware; the Dart
                            // dialog already carries the manual path, so the
                            // failure must stay visible but never crash.
                            result.error("no_settings_screen", error.message, null)
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "path is required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            installApk(File(path))
                            result.success(null)
                        } catch (error: SecurityException) {
                            result.error("signature_mismatch", error.message, null)
                        } catch (error: IllegalStateException) {
                            result.error("version_downgrade", error.message, null)
                        } catch (error: Exception) {
                            result.error("install_failed", error.message, null)
                        }
                    }
                    "installedSignature" -> result.success(installedSignature())
                    "installedVersion" -> result.success(installedVersionInfo())
                    "requestUninstall" -> {
                        requestUninstall()
                        result.success(null)
                    }
                    "copyToDownloads" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("displayName")
                        val mime = call.argument<String>("mimeType")
                        if (path == null || name == null || mime == null) {
                            result.error("bad_args", "path, displayName and mimeType are required", null)
                            return@setMethodCallHandler
                        }
                        result.success(copyToDownloads(File(path), name, mime))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, powerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPowerSaveMode" -> result.success(isPowerSaveMode())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, frameRateChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setFrameRate" -> {
                        val rate = call.argument<Number>("rate")?.toFloat() ?: 0f
                        result.success(setFrameRate(rate))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Votes for [rate] Hz on the window surface; zero clears the vote.
     *
     * Some vendors ignore `preferredDisplayModeId` (Honor reports
     * `mIgnorePreferredRefreshRate: true`), but the per-surface frame-rate vote
     * still reaches the display manager, so the panel can keep the requested
     * rate instead of waiting for the next touch.
     */
    private fun setFrameRate(rate: Float): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false
        val surface = flutterSurfaceView?.holder?.surface ?: return false
        if (!surface.isValid) return false
        surface.setFrameRate(
            rate,
            Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE,
            Surface.CHANGE_FRAME_RATE_ALWAYS
        )
        return true
    }

    /** Whether the system is in battery-saver mode (Android 5+). */
    private fun isPowerSaveMode(): Boolean {
        val power = getSystemService(POWER_SERVICE) as? PowerManager ?: return false
        return power.isPowerSaveMode
    }

    private fun canRequestPackageInstalls(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return packageManager.canRequestPackageInstalls()
    }

    /**
     * Opens the system screen where installs from this app are allowed.
     *
     * Vendor skins do not all ship a resolver for the standard Android 8+
     * action: on Honor MagicOS 10 only the pre-O action name
     * (`android.settings.MANAGE_UNKNOWN_APP_SOURCES`) resolves, and the
     * standard one throws [ActivityNotFoundException], which used to crash
     * the app right when the user tried to grant the permission. So walk the
     * chain and stop at the first screen that opens; the app-details page is
     * the last resort that exists on every build.
     */
    private fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val actions = listOf(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            "android.settings.MANAGE_UNKNOWN_APP_SOURCES",
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        )
        val data = Uri.parse("package:$packageName")
        for (action in actions) {
            try {
                startActivity(
                    Intent(action).setData(data).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                return
            } catch (error: ActivityNotFoundException) {
                continue
            }
        }
        throw IllegalStateException(
            "No settings screen handles install permission on this device"
        )
    }

    /**
     * Opens the system uninstall confirmation for this app.
     *
     * Only used by the rollback wizard after the user confirmed; the system
     * dialog is the single place where the deletion actually happens.
     */
    private fun requestUninstall() {
        val intent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$packageName"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    /**
     * Copies [source] into the public Downloads folder via MediaStore.
     *
     * Returns the content URI on Android 10+, or null on older systems where
     * the wizard falls back to the share sheet.
     */
    private fun copyToDownloads(source: File, displayName: String, mimeType: String): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        if (!source.exists()) return null
        val values = android.content.ContentValues().apply {
            put(android.provider.MediaStore.Downloads.DISPLAY_NAME, displayName)
            put(android.provider.MediaStore.Downloads.MIME_TYPE, mimeType)
        }
        val resolver = contentResolver
        val uri = resolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: return null
        try {
            resolver.openOutputStream(uri)?.use { output ->
                source.inputStream().use { input -> input.copyTo(output) }
            } ?: return null
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            return null
        }
        return uri.toString()
    }

    /**
     * Verifies that [apk] is signed with the same key as the installed app and
     * then opens the system installer.
     */
    private fun installApk(apk: File) {
        if (!apk.exists()) {
            throw IllegalArgumentException("APK not found: ${apk.absolutePath}")
        }

        val archive = packageManager.getPackageArchiveInfo(
            apk.absolutePath,
            PackageManager.GET_SIGNING_CERTIFICATES
        ) ?: throw IllegalArgumentException("Cannot read APK metadata")

        val archivePackage = archive.packageName
        if (archivePackage != packageName) {
            throw SecurityException(
                "APK package $archivePackage does not match $packageName"
            )
        }

        val archiveSignature = signatureOf(archive)
        val installedSignature = installedSignature()
        if (archiveSignature != null && installedSignature != null &&
            archiveSignature != installedSignature
        ) {
            throw SecurityException(
                "APK is signed with a different key than the installed app"
            )
        }

        // Android rejects a lower versionCode with a generic "package is
        // invalid" message, so report the real reason here instead.
        val archiveCode = versionCodeOf(archive)
        val installedCode = versionCodeOf(packageInfo())
        if (archiveCode <= installedCode) {
            throw IllegalStateException(
                "APK versionCode $archiveCode is not newer than the installed $installedCode"
            )
        }

        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.updateprovider",
            apk
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    /** SHA-256 of the installed signing certificate, or null when unknown. */
    private fun installedSignature(): String? =
        signatureOf(packageInfo(PackageManager.GET_SIGNING_CERTIFICATES))

    /** Version name and code the system reports for the installed app. */
    private fun installedVersionInfo(): Map<String, Any> {
        val info = packageInfo()
        return mapOf(
            "name" to (info.versionName ?: ""),
            "code" to versionCodeOf(info),
        )
    }

    private fun packageInfo(flags: Int = 0): PackageInfo =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(flags.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, flags)
        }

    private fun versionCodeOf(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }

    private fun signatureOf(info: PackageInfo): String? {
        val signingInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo
        } else {
            null
        }
        val signatures = if (signingInfo != null) {
            if (signingInfo.hasMultipleSigners()) {
                signingInfo.apkContentsSigners
            } else {
                signingInfo.signingCertificateHistory
            }
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        } ?: return null
        val first = signatures.firstOrNull() ?: return null
        val digest = MessageDigest.getInstance("SHA-256").digest(first.toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }
}
