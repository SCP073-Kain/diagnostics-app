package com.diagnostics.batteryprobe

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Точка входа №1: `adb shell am broadcast --include-stopped-packages -n
 * com.diagnostics.batteryprobe/.ProbeReceiver`. Флаг обязателен: сразу
 * после adb install приложение в stopped state, и без него broadcast
 * молча не доставляется (проверено на Honor/MagicOS).
 *
 * Вызывающий проверяется по UID отправителя (только root/adb shell):
 * Binder.getCallingUid() внутри onReceive всегда даёт system (1000),
 * поэтому честный источник — getSentFromUid() (API 34+); на старых API
 * отправителя определить нельзя — приёмник разрешён (зонд только читает
 * и пишет в свой каталог).
 */
class ProbeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (!ShellGuard.allowed(ShellGuard.sentFromUid(this))) return
        val pendingResult = goAsync()
        try {
            BatteryProbe.runAndReport(context)
        } finally {
            pendingResult.finish()
        }
    }
}
