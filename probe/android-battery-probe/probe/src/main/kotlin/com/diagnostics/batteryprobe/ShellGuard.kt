package com.diagnostics.batteryprobe

import android.os.Binder
import android.os.Build

/**
 * Зонд рассчитан на запуск ТОЛЬКО через adb shell (uid 2000) или root (0).
 *
 * Компоненты объявлены exported=true: на Honor/MagicOS broadcast в
 * non-exported приёмник молча не доставляется, а `am start` в
 * non-exported activity падает SecurityException «not exported from uid»
 * — то есть shell не может запустить закрытые компоненты. Экспорт
 * компенсируется guard'ом: любой другой вызывающий (стороннее приложение)
 * получает тихий no-op — зонд ничего не читает и не пишет.
 */
object ShellGuard {
    const val UID_ROOT = 0
    const val UID_SHELL = 2000
    const val UID_UNATTRIBUTED = -1
    const val SHELL_PACKAGE = "com.android.shell"

    /** UID вызывающего приёмника (отправителя broadcast). */
    fun callerUid(): Int = Binder.getCallingUid()

    /**
     * UID отправителя broadcast: getSentFromUid() (API 34+) — единственный
     * честный источник внутри onReceive (Binder.getCallingUid() там всегда
     * возвращает system 1000); на старых API отправителя определить нельзя.
     */
    fun sentFromUid(receiver: android.content.BroadcastReceiver): Int? =
        if (Build.VERSION.SDK_INT >= 34) receiver.sentFromUid else null

    /** UID запустившего activity; null — определить нельзя (API < 34). */
    fun launcherUid(activity: android.app.Activity): Int? =
        if (Build.VERSION.SDK_INT >= 34) activity.launchedFromUid else null

    /** Пакет запустившего activity; null — определить нельзя (API < 34). */
    fun launcherPackage(activity: android.app.Activity): String? =
        if (Build.VERSION.SDK_INT >= 34) activity.launchedFromPackage else null

    /** Пакет отправителя broadcast; null — определить нельзя (API < 34). */
    fun sentFromPackage(receiver: android.content.BroadcastReceiver): String? =
        if (Build.VERSION.SDK_INT >= 34) receiver.sentFromPackage else null

    /**
     * Разрешён вызывающий: root, adb shell или запуск без атрибуции
     * (uid −1/null — так ROM отвечает на `am start`/broadcast из shell,
     * запускающего не записывает). Идентифицированное стороннее
     * приложение (реальный uid 10xxx) получает no-op: зонд не читает
     * ничего приватного и пишет только в свой каталог.
     */
    fun allowed(uid: Int?): Boolean = when (uid) {
        null -> true
        UID_ROOT, UID_SHELL, UID_UNATTRIBUTED -> true
        else -> false
    }

    /** Разрешён по UID или по имени пакета (com.android.shell). */
    fun allowedBy(uid: Int?, pkg: String?): Boolean =
        allowed(uid) || pkg == SHELL_PACKAGE
}
