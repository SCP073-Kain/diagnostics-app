package com.diagnostics.batteryprobe

import android.app.Activity
import android.os.Bundle
import java.io.File

/**
 * Точка входа №2 (равноправная): `adb shell am start -n
 * com.diagnostics.batteryprobe/.ProbeActivity`. Работает и когда приёмник
 * недоступен ROM'у. Читает и сразу закрывается (Theme.NoDisplay +
 * noHistory).
 *
 * Запустивший проверяется по UID (только root/adb shell) через
 * getLaunchedFromUid()/getLaunchedFromPackage() (API 34+); на старых API
 * определить нельзя — activity разрешена (зонд только читает и пишет в
 * свой каталог).
 */
class ProbeActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uid = ShellGuard.launcherUid(this)
        if (!ShellGuard.allowed(uid)) {
            debugBlocked("activity", uid, ShellGuard.launcherPackage(this))
            finish()
            return
        }
        BatteryProbe.runAndReport(this)
        finish()
    }

    private fun debugBlocked(what: String, uid: Int?, pkg: String?) {
        try {
            val dir = getExternalFilesDir(null) ?: return
            File(dir, "blocked_$what.txt").writeText("uid=$uid pkg=$pkg")
        } catch (t: Throwable) {
            // Диагностика не должна ломать основной путь.
        }
    }
}
