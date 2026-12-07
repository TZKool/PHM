package com.geostamp.watermark.util

import com.geostamp.watermark.model.CoordFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

object Formatters {
    private val WEEK_CN = arrayOf("星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六")

    fun weekday(time: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = if (time > 0) time else System.currentTimeMillis() }
        return WEEK_CN[c.get(Calendar.DAY_OF_WEEK) - 1]
    }

    fun fmt(pattern: String, time: Long): String {
        val t = if (time > 0) time else System.currentTimeMillis()
        return SimpleDateFormat(pattern, Locale.CHINA).format(Date(t))
    }

    fun decimal(value: Double, digits: Int = 6): String =
        String.format(Locale.US, "%.${digits}f", value)

    /** 十进制度 -> 度分秒，例如 46°16'20.6"N */
    fun dms(value: Double, isLat: Boolean): String {
        val dir = if (isLat) (if (value >= 0) "N" else "S") else (if (value >= 0) "E" else "W")
        val abs = kotlin.math.abs(value)
        val d = abs.toInt()
        val mFull = (abs - d) * 60
        val m = mFull.toInt()
        val s = (mFull - m) * 60
        return String.format(Locale.US, "%d°%02d'%04.1f\"%s", d, m, s, dir)
    }

    fun coordPair(
        lat: Double, lng: Double, format: CoordFormat,
        withLabel: Boolean = false, digits: Int = 6,
    ): String {
        val latS = if (format == CoordFormat.DMS) dms(lat, true)
        else decimal(lat, digits) + if (lat >= 0) "°N" else "°S"
        val lngS = if (format == CoordFormat.DMS) dms(lng, false)
        else decimal(lng, digits) + if (lng >= 0) "°E" else "°W"
        return if (withLabel) "纬度 $latS   经度 $lngS" else "$latS  $lngS"
    }

    fun distance(meters: Int?): String = when {
        meters == null -> ""
        meters < 1000 -> "${meters}m"
        else -> String.format(Locale.US, "%.1fkm", meters / 1000f)
    }
}
