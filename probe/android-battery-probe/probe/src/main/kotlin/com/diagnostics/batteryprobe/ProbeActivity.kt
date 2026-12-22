package com.diagnostics.batteryprobe

import android.app.Activity
import android.os.Bundle

/**
 * Точка входа №2 (запасная): `adb shell am start -n com.diagnostics.batteryprobe/.ProbeActivity`.
 * Читает и сразу закрывается (Theme.NoDisplay + noHistory).
 */
class ProbeActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        BatteryProbe.runAndReport(this)
        finish()
    }
}
