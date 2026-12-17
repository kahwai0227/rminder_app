package com.example.rminder_app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

object DetectedTransactionStore {
    private const val PREFS_NAME = "rminder_notif_capture"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_INCLUDE_SMS = "include_sms"
    private const val KEY_PENDING = "pending_json"
    private const val KEY_RECENT_IDS = "recent_ids_json"
    private const val MAX_PENDING = 30
    private const val MAX_RECENT_IDS = 60

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, true)

    @Synchronized
    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
    }

    @Synchronized
    fun isIncludeSms(context: Context): Boolean =
        prefs(context).getBoolean(KEY_INCLUDE_SMS, true)

    @Synchronized
    fun setIncludeSms(context: Context, includeSms: Boolean) {
        prefs(context).edit().putBoolean(KEY_INCLUDE_SMS, includeSms).apply()
    }

    @Synchronized
    fun enqueueIfNew(context: Context, item: JSONObject): Boolean {
        val id = item.optString("id", "")
        if (id.isEmpty()) return false

        val p = prefs(context)
        val recentArr = try {
            JSONArray(p.getString(KEY_RECENT_IDS, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        for (i in 0 until recentArr.length()) {
            if (recentArr.optString(i) == id) {
                return false
            }
        }

        val pendingArr = try {
            JSONArray(p.getString(KEY_PENDING, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        for (i in 0 until pendingArr.length()) {
            if (pendingArr.optJSONObject(i)?.optString("id") == id) {
                return false
            }
        }

        // Prepend newest item
        val nextPending = JSONArray()
        nextPending.put(item)
        for (i in 0 until minOf(pendingArr.length(), MAX_PENDING - 1)) {
            nextPending.put(pendingArr.get(i))
        }

        val nextRecent = JSONArray()
        nextRecent.put(id)
        for (i in 0 until minOf(recentArr.length(), MAX_RECENT_IDS - 1)) {
            nextRecent.put(recentArr.get(i))
        }

        p.edit()
            .putString(KEY_PENDING, nextPending.toString())
            .putString(KEY_RECENT_IDS, nextRecent.toString())
            .apply()
        return true
    }

    @Synchronized
    fun getPendingList(context: Context): List<Map<String, Any>> {
        val raw = prefs(context).getString(KEY_PENDING, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
        val list = mutableListOf<Map<String, Any>>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            list.add(jsonToMap(obj))
        }
        return list
    }

    @Synchronized
    fun removeById(context: Context, id: String) {
        val p = prefs(context)
        val raw = p.getString(KEY_PENDING, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
        val next = JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            if (obj.optString("id") != id) {
                next.put(obj)
            }
        }
        p.edit().putString(KEY_PENDING, next.toString()).apply()
    }

    @Synchronized
    fun clearPending(context: Context) {
        prefs(context).edit().putString(KEY_PENDING, "[]").apply()
    }

    fun jsonToMap(obj: JSONObject): Map<String, Any> = mapOf(
        "id" to obj.optString("id", ""),
        "packageName" to obj.optString("packageName", ""),
        "sourceName" to obj.optString("sourceName", "Bank"),
        "amount" to obj.optDouble("amount", 0.0),
        "merchant" to obj.optString("merchant", ""),
        "timestampMs" to obj.optLong("timestampMs", System.currentTimeMillis()),
        "rawTitle" to obj.optString("rawTitle", ""),
        "rawText" to obj.optString("rawText", "")
    )
}
