package com.diagnostics.batteryprobe

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.util.Log
import java.io.File
import java.lang.reflect.Field

/**
 * Зонд батареи: одноразовое чтение состояния батареи без каких-либо разрешений.
 *
 * Результат — компактный JSON в двух каналах:
 *  - logcat: одна строка с тегом BATTERY_PROBE (длинные строки режутся на куски "#i/n#");
 *  - файл: getExternalFilesDir(null)/battery_probe.json (полный JSON, перезапись).
 *
 * Контракт с десктопным парсером: ключи values фиксированы, отсутствующие
 * значения — null плюс код причины в reasons (EXTRA_MISSING,
 * PROPERTY_UNSUPPORTED, REFLECTION_UNAVAILABLE, READ_FAILED).
 */
object BatteryProbe {

    const val PROBE_VERSION: String = "1.0.0"

    private const val TAG = "BATTERY_PROBE"
    private const val LOG_LINE_LIMIT = 3000
    private const val LOG_CHUNK_SIZE = 2900

    private const val REASON_EXTRA_MISSING = "EXTRA_MISSING"
    private const val REASON_PROPERTY_UNSUPPORTED = "PROPERTY_UNSUPPORTED"
    private const val REASON_REFLECTION_UNAVAILABLE = "REFLECTION_UNAVAILABLE"
    private const val REASON_READ_FAILED = "READ_FAILED"

    fun runAndReport(context: Context) {
        try {
            val json = buildJson(context)
            logJson(json)
            writeFile(context, json)
        } catch (t: Throwable) {
            // Even a failed probe must be visible on the desktop side:
            // the failure text goes to the same BATTERY_PROBE tag.
            android.util.Log.e(TAG, "PROBE_ERROR " + t.stackTraceToString())
        }
    }

    // ------------------------------------------------------------------ чтение

    private fun buildJson(context: Context): String {
        val batteryManager =
            context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
        val sticky: Intent? = try {
            context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } catch (t: Throwable) {
            null
        }

        val values = LinkedHashMap<String, Any?>()
        val estimates = ArrayList<String>()
        val reasons = LinkedHashMap<String, String>()

        fun put(key: String, reading: Pair<Any?, String?>) {
            values[key] = reading.first
            val reason = reading.second
            if (reading.first == null && reason != null) {
                reasons[key] = reason
            }
        }

        put("levelPct", readLevelPct(sticky))
        put("temperatureC", readTemperatureC(sticky))
        put("voltageV", readVoltageV(sticky))
        put("status", readStickyInt(sticky, BatteryManager.EXTRA_STATUS))
        put("health", readStickyInt(sticky, BatteryManager.EXTRA_HEALTH))
        put("plugged", readStickyInt(sticky, BatteryManager.EXTRA_PLUGGED))
        put("technology", readTechnology(sticky))
        put("cycleCount", readCycleCount(sticky))
        put("stateOfHealthPct", readStateOfHealthPct(batteryManager))
        put("manufacturingDateRaw", readManufacturingDate(sticky))

        val chargeCounter =
            readLongProperty(batteryManager, BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)
        val capacity =
            readIntProperty(batteryManager, BatteryManager.BATTERY_PROPERTY_CAPACITY)
        put("chargeCounterUah", chargeCounter)
        put("capacityPct", capacity)
        put(
            "currentNowUa",
            readIntProperty(batteryManager, BatteryManager.BATTERY_PROPERTY_CURRENT_NOW),
        )
        put(
            "currentAverageUa",
            readIntProperty(batteryManager, BatteryManager.BATTERY_PROPERTY_CURRENT_AVERAGE),
        )
        put(
            "energyCounterUwh",
            readLongProperty(batteryManager, BatteryManager.BATTERY_PROPERTY_ENERGY_COUNTER),
        )
        val estimate = estimateFullChargeMah(chargeCounter.first, capacity.first)
        put("estimatedFullChargeMah", estimate to null)
        if (estimate != null) {
            estimates.add("estimatedFullChargeMah")
        }

        return encodeJson(
            serial = readDeviceSerial(),
            capturedAtMs = System.currentTimeMillis(),
            values = values,
            estimates = estimates,
            reasons = reasons,
        )
    }

    private fun readLevelPct(sticky: Intent?): Pair<Any?, String?> {
        val level = sticky?.getIntExtra(BatteryManager.EXTRA_LEVEL, Int.MIN_VALUE) ?: Int.MIN_VALUE
        val scale = sticky?.getIntExtra(BatteryManager.EXTRA_SCALE, Int.MIN_VALUE) ?: Int.MIN_VALUE
        if (level == Int.MIN_VALUE || scale == Int.MIN_VALUE || scale <= 0) {
            return null to REASON_EXTRA_MISSING
        }
        return (level * 100 / scale) to null
    }

    private fun readTemperatureC(sticky: Intent?): Pair<Any?, String?> {
        val tenths =
            sticky?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE) ?: Int.MIN_VALUE
        if (tenths == Int.MIN_VALUE) {
            return null to REASON_EXTRA_MISSING
        }
        return (tenths / 10.0) to null
    }

    private fun readVoltageV(sticky: Intent?): Pair<Any?, String?> {
        val millivolts =
            sticky?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, Int.MIN_VALUE) ?: Int.MIN_VALUE
        if (millivolts == Int.MIN_VALUE) {
            return null to REASON_EXTRA_MISSING
        }
        return (millivolts / 1000.0) to null
    }

    private fun readStickyInt(sticky: Intent?, extraName: String): Pair<Any?, String?> {
        val value = sticky?.getIntExtra(extraName, Int.MIN_VALUE) ?: Int.MIN_VALUE
        if (value == Int.MIN_VALUE) {
            return null to REASON_EXTRA_MISSING
        }
        return value to null
    }

    private fun readTechnology(sticky: Intent?): Pair<Any?, String?> {
        val value = sticky?.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY)
        return if (value == null) null to REASON_EXTRA_MISSING else value to null
    }

    private fun readCycleCount(sticky: Intent?): Pair<Any?, String?> {
        val extraKey: String? = try {
            val field: Field = BatteryManager::class.java.getField("EXTRA_CYCLE_COUNT")
            field.get(null) as? String
        } catch (t: Throwable) {
            return null to REASON_REFLECTION_UNAVAILABLE
        }
        if (extraKey == null || sticky?.hasExtra(extraKey) != true) {
            return null to REASON_EXTRA_MISSING
        }
        val value = try {
            sticky.getIntExtra(extraKey, Int.MIN_VALUE)
        } catch (t: Throwable) {
            return null to REASON_READ_FAILED
        }
        return if (value == Int.MIN_VALUE) null to REASON_EXTRA_MISSING else value to null
    }

    private fun readStateOfHealthPct(batteryManager: BatteryManager?): Pair<Any?, String?> {
        if (batteryManager == null) {
            return null to REASON_READ_FAILED
        }
        val constants: List<Int> = try {
            BatteryManager::class.java.fields.mapNotNull { field ->
                try {
                    val isCandidate = field.type == Int::class.javaPrimitiveType &&
                        field.name.contains("STATE_OF_HEALTH")
                    if (isCandidate) field.getInt(null) else null
                } catch (t: Throwable) {
                    null
                }
            }
        } catch (t: Throwable) {
            return null to REASON_REFLECTION_UNAVAILABLE
        }
        if (constants.isEmpty()) {
            return null to REASON_REFLECTION_UNAVAILABLE
        }
        for (constant in constants) {
            val value = try {
                batteryManager.getIntProperty(constant)
            } catch (t: Throwable) {
                Int.MIN_VALUE
            }
            if (value != Int.MIN_VALUE && value > 0) {
                return value to null
            }
        }
        return null to REASON_PROPERTY_UNSUPPORTED
    }

    private fun readManufacturingDate(sticky: Intent?): Pair<Any?, String?> {
        val extraKeys: List<String> = try {
            BatteryManager::class.java.fields.mapNotNull { field ->
                try {
                    val isCandidate = field.type == String::class.java &&
                        field.name.contains("MANUFACTURING") &&
                        field.name.contains("DATE")
                    if (isCandidate) field.get(null) as? String else null
                } catch (t: Throwable) {
                    null
                }
            }
        } catch (t: Throwable) {
            return null to REASON_REFLECTION_UNAVAILABLE
        }
        if (extraKeys.isEmpty()) {
            return null to REASON_REFLECTION_UNAVAILABLE
        }
        val extras = sticky?.extras ?: return null to REASON_EXTRA_MISSING
        for (key in extraKeys) {
            if (!extras.containsKey(key)) {
                continue
            }
            val value: Any? = try {
                extras.get(key)
            } catch (t: Throwable) {
                null
            }
            // Тип extra заранее неизвестен: числа отдаём как long, строки как есть.
            return when (value) {
                is Number -> value.toLong() to null
                is String -> value to null
                null -> null to REASON_EXTRA_MISSING
                else -> value.toString() to null
            }
        }
        return null to REASON_EXTRA_MISSING
    }

    private fun readIntProperty(batteryManager: BatteryManager?, property: Int): Pair<Any?, String?> {
        if (batteryManager == null) {
            return null to REASON_READ_FAILED
        }
        val value = try {
            batteryManager.getIntProperty(property)
        } catch (t: Throwable) {
            Int.MIN_VALUE
        }
        return if (value == Int.MIN_VALUE) null to REASON_PROPERTY_UNSUPPORTED else value to null
    }

    private fun readLongProperty(batteryManager: BatteryManager?, property: Int): Pair<Any?, String?> {
        if (batteryManager == null) {
            return null to REASON_READ_FAILED
        }
        val value = try {
            batteryManager.getLongProperty(property)
        } catch (t: Throwable) {
            Long.MIN_VALUE
        }
        return if (value == Long.MIN_VALUE) null to REASON_PROPERTY_UNSUPPORTED else value to null
    }

    /**
     * Оценка полной ёмкости в мА·ч: chargeCounterUah / capacityPct * 100 / 1000.
     * Целочисленная арифметика — как в контракте. Это ОЦЕНКА: поле попадает
     * в "estimates" только если посчитано.
     */
    private fun estimateFullChargeMah(chargeCounterUah: Any?, capacityPct: Any?): Any? {
        val charge = chargeCounterUah as? Long ?: return null
        val capacity = capacityPct as? Int ?: return null
        if (charge <= 0 || capacity <= 0) {
            return null
        }
        return charge / capacity * 100 / 1000
    }

    /**
     * Серийник без разрешений: Build.getSerial() требует READ_PHONE_STATE и
     * обычно кидает SecurityException (ожидаемый путь к fallback), затем
     * ro.serialno через SystemProperties. Пусто везде — null.
     */
    private fun readDeviceSerial(): String? {
        if (Build.VERSION.SDK_INT >= 26) {
            try {
                val value = Build.getSerial()?.trim()
                if (!value.isNullOrEmpty() && !value.equals("unknown", ignoreCase = true)) {
                    return value
                }
            } catch (t: Throwable) {
                // нет READ_PHONE_STATE — идём в fallback
            }
        } else {
            try {
                val value = Build.SERIAL?.trim()
                if (!value.isNullOrEmpty() && !value.equals("unknown", ignoreCase = true)) {
                    return value
                }
            } catch (t: Throwable) {
                // на SDK < 26 читается без разрешения
            }
        }
        return try {
            val systemProperties = Class.forName("android.os.SystemProperties")
            val get = systemProperties.getMethod("get", String::class.java)
            val value = (get.invoke(null, "ro.serialno") as? String)?.trim()
            value?.takeIf { it.isNotEmpty() }
        } catch (t: Throwable) {
            null
        }
    }

    // -------------------------------------------------------------------- JSON

    private fun encodeJson(
        serial: String?,
        capturedAtMs: Long,
        values: LinkedHashMap<String, Any?>,
        estimates: List<String>,
        reasons: LinkedHashMap<String, String>,
    ): String {
        val sb = StringBuilder(1024)
        sb.append('{')
        sb.append("\"probeVersion\":").append(quote(PROBE_VERSION))
        sb.append(",\"deviceSerial\":").append(serial?.let { quote(it) } ?: "null")
        sb.append(",\"capturedAtMs\":").append(capturedAtMs)
        sb.append(",\"values\":{")
        appendEntries(sb, values)
        sb.append("},\"estimates\":[")
        estimates.forEachIndexed { index, name ->
            if (index > 0) sb.append(',')
            sb.append(quote(name))
        }
        sb.append("],\"reasons\":{")
        appendEntries(sb, reasons)
        sb.append("}}")
        return sb.toString()
    }

    private fun appendEntries(sb: StringBuilder, entries: Map<String, Any?>) {
        var first = true
        for ((key, value) in entries) {
            if (!first) sb.append(',')
            first = false
            sb.append(quote(key)).append(':').append(jsonValue(value))
        }
    }

    private fun jsonValue(value: Any?): String = when (value) {
        null -> "null"
        is Int, is Long -> value.toString()
        is Double -> formatDouble(value)
        else -> quote(value.toString())
    }

    /** °C и В — величины порядка единиц, Double.toString в этом диапазоне без экспоненты. */
    private fun formatDouble(value: Double): String =
        if (value.isNaN() || value.isInfinite()) "null" else value.toString()

    private fun quote(s: String): String {
        val sb = StringBuilder(s.length + 2)
        sb.append('"')
        for (ch in s) {
            when (ch) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                '\b' -> sb.append("\\b")
                '\u000C' -> sb.append("\\f")
                else ->
                    if (ch < ' ') sb.append("\\u").append(String.format("%04x", ch.code))
                    else sb.append(ch)
            }
        }
        sb.append('"')
        return sb.toString()
    }

    // ------------------------------------------------------------------ каналы

    private fun logJson(json: String) {
        try {
            if (json.length <= LOG_LINE_LIMIT) {
                Log.i(TAG, json)
                return
            }
            val chunks = (json.length + LOG_CHUNK_SIZE - 1) / LOG_CHUNK_SIZE
            for (index in 0 until chunks) {
                val from = index * LOG_CHUNK_SIZE
                val to = minOf(from + LOG_CHUNK_SIZE, json.length)
                Log.i(TAG, "#${index + 1}/$chunks#" + json.substring(from, to))
            }
        } catch (t: Throwable) {
            // логирование не должно ронять зонд
        }
    }

    private fun writeFile(context: Context, json: String) {
        try {
            val dir = context.getExternalFilesDir(null) ?: return
            File(dir, "battery_probe.json").writeText(json, Charsets.UTF_8)
        } catch (t: Throwable) {
            // запись файла не критична
        }
    }
}
