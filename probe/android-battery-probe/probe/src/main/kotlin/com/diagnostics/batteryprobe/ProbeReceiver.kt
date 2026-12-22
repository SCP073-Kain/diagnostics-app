package com.diagnostics.batteryprobe

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Точка входа №1: `adb shell am broadcast -n com.diagnostics.batteryprobe/.ProbeReceiver`.
 * Чтение мгновенное; goAsync() + finish() даёт приёмнику гарантированное окно.
 */
class ProbeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val pendingResult = goAsync()
        try {
            BatteryProbe.runAndReport(context)
        } finally {
            pendingResult.finish()
        }
    }
}
