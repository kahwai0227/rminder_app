package com.example.rminder_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.util.Locale

class TransactionNotificationListenerService : NotificationListenerService() {

    companion object {
        const val CHANNEL_ID = "rminder_auto_capture"
        const val CHANNEL_NAME = "Detected Transactions"
        const val EXTRA_DETECTED_TRANSACTION_ID = "rminder_detected_transaction_id"

        @Volatile
        var onTransactionDetected: ((Map<String, Any>) -> Unit)? = null

        private val supportedApps = mapOf(
            // eWallets
            "my.com.tngdigital.ewallet" to "Touch 'n Go eWallet",
            "my.com.myboost" to "Boost",
            "com.grabtaxi.passenger" to "GrabPay",
            "com.shopee.my" to "ShopeePay",
            "com.bigpayme.mobile" to "BigPay",
            "com.setel.mobile" to "Setel",
            "com.google.android.apps.walletnfcrel" to "Google Wallet",
            "com.samsung.android.spay" to "Samsung Wallet",
            // Malaysian Banks
            "com.maybank2u.life" to "Maybank MAE",
            "my.com.maybank2u.m2umobile" to "Maybank2u",
            "com.cimbmalaysia.cimbclicks" to "CIMB Clicks",
            "my.com.cimb.octo" to "CIMB OCTO",
            "com.cimb.octo" to "CIMB OCTO",
            "com.publicbank.pbengage" to "PB engage MY",
            "com.pbb.mypb" to "MyPB",
            "com.rhbgroup.rhbmobilebanking" to "RHB Mobile",
            "my.com.hongleongbank.mobile" to "HLB Connect",
            "com.ambank.amonline" to "AmOnline",
            "com.bankislam.bimbmobile" to "Bank Islam",
            "my.com.alliancebank.allianceonline" to "Alliance Bank",
            "my.com.affinbank.affinalways" to "Affin Always",
            "com.uob.tmrw.my" to "UOB TMRW",
            "com.ocbc.mobile.my" to "OCBC Malaysia",
            "my.com.hsbc.hsbcmalaysia" to "HSBC Malaysia",
            "my.com.gxbank.app" to "GXBank",
            "my.com.aeonbank.mobile" to "AEON Bank",
            "my.com.boostbank.app" to "Boost Bank",
            "my.com.bsn.mybsn" to "myBSN"
        )

        private val smsPackages = setOf(
            "com.google.android.apps.messaging",
            "com.samsung.android.messaging",
            "com.android.mms"
        )

        private val telcoPrefixRegex = Regex(
            "^\\s*RM\\s*0(?:\\.00)?\\b[:\\-\\s]*",
            RegexOption.IGNORE_CASE
        )

        private val amountRegex = Regex(
            "(?:RM|MYR)\\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?|[0-9]+(?:\\.[0-9]{1,2})?)",
            RegexOption.IGNORE_CASE
        )

        private val ignoreRegex = Regex(
            "\\b(otp|tac|pac|verification\\s+code|one[\\-\\s]time\\s+password|secure2u\\s+approval\\s+request|" +
                "cashback\\s+voucher|promo\\s+code|up\\s+to\\s+rm|win\\s+up\\s+to|enjoy\\s+up\\s+to|get\\s+up\\s+to|" +
                "discount\\s+of|off\\s+your|claim\\s+your|failed|declined|unsuccessful|rejected|expired|" +
                "received|credited|you\\s+got|incoming|refund(?:ed)?|reload\\s+successful|top[\\-\\s]?up\\s+successful|" +
                "cash[\\-\\s]?in|money\\s+received)\\b",
            RegexOption.IGNORE_CASE
        )

        private val outgoingRegex = Regex(
            "\\b(paid|payment|spent|spend|charged|charge|deducted|deduction|debited|debit|" +
                "purchase|purchased|transferred|transfer|duitnow|qrpay|qr\\s+pay|auto[\\-\\s]?debit|" +
                "toll|bill\\s+payment|jompay|fpx|checkout|transaction\\s+successful|trx|withdrawn|withdrawal)\\b",
            RegexOption.IGNORE_CASE
        )

        private val bankSmsHintRegex = Regex(
            "\\b(maybank|m2u|mae|cimb|public\\s+bank|pbb|rhb|hlb|hong\\s+leong|ambank|bank\\s+islam|" +
                "alliance|affin|uob|ocbc|hsbc|bsn|gxbank|aeon\\s+bank|tng|touch\\s*.\\s*n\\s+go|duitnow|visa|mastercard|card\\s+ending)\\b",
            RegexOption.IGNORE_CASE
        )

        private val merchantPatterns = listOf(
            Regex(
                "\\b(?:paid|payment(?:\\s+of)?|transferred|transfer(?:\\s+of)?|sent)\\s+(?:(?:RM|MYR)\\s*[0-9,\\.]+\\s+)?(?:to|at)\\s+([A-Za-z0-9&\\.\\-\\s\\/\\*]+?)(?=\\s+(?:via|using|with|on|from|for|was|is|has|succeeded|successful|successfully|approved|completed|ref|reference|at\\s+\\d)|[\\.\\!\\,\\n]|$)",
                RegexOption.IGNORE_CASE
            ),
            Regex(
                "\\b(?:spent|charged|purchase(?:d)?|debited|deducted|toll(?:\\s+payment)?)\\b.*?\\b(?:at|to|for)\\s+([A-Za-z0-9&\\.\\-\\s\\/\\*]+?)(?=\\s+(?:via|using|with|on|from|was|is|has|approved|succeeded|successful|successfully|completed|ref|ending)|[\\.\\!\\,\\n]|$)",
                RegexOption.IGNORE_CASE
            ),
            Regex(
                "\\b(?:merchant|recipient|beneficiary|payee)\\s*[:\\-]\\s*([A-Za-z0-9&\\.\\-\\s\\/\\*]+?)(?=[\\.\\!\\,\\n]|$)",
                RegexOption.IGNORE_CASE
            )
        )

        private val genericMerchantRegex = Regex(
            "^(your|account|card|ewallet|wallet|duitnow\\s+qr)$",
            RegexOption.IGNORE_CASE
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == applicationContext.packageName) return

        val notification = sbn.notification ?: return
        // Skip ongoing or group summary notifications
        if ((notification.flags and Notification.FLAG_ONGOING_EVENT) != 0) return
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return

        if (!DetectedTransactionStore.isEnabled(this)) return

        val isKnownFinanceApp = supportedApps.containsKey(pkg)
        val isSms = smsPackages.contains(pkg)
        if (!isKnownFinanceApp && !(isSms && DetectedTransactionStore.isIncludeSms(this))) {
            return
        }

        val extras = notification.extras ?: return
        val rawTitle = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val shortText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val rawText = if (bigText.length >= shortText.length) bigText else shortText
        if (rawTitle.isEmpty() && rawText.isEmpty()) return

        val sanitizedTitle = rawTitle.replaceFirst(telcoPrefixRegex, "")
        val sanitizedText = rawText.replaceFirst(telcoPrefixRegex, "")
        val combined = "$sanitizedTitle $sanitizedText".trim()

        if (isSms && !bankSmsHintRegex.containsMatchIn(combined)) return
        if (ignoreRegex.containsMatchIn(combined)) return
        if (!outgoingRegex.containsMatchIn(combined)) return

        val amountMatch = amountRegex.find(sanitizedText) ?: amountRegex.find(sanitizedTitle) ?: return
        val amountStr = amountMatch.groupValues[1].replace(",", "")
        val amount = amountStr.toDoubleOrNull() ?: return
        if (amount <= 0.0) return

        val merchant = extractMerchant(sanitizedText, sanitizedTitle)
        val sourceName = resolveSourceName(pkg, combined)
        val ts = if (sbn.postTime > 0L) sbn.postTime else System.currentTimeMillis()
        val bucket = ts / 120000L
        val id = String.format(
            Locale.US,
            "%s_%.2f_%s_%d",
            pkg,
            amount,
            merchant.lowercase(Locale.US),
            bucket
        )

        val item = JSONObject().apply {
            put("id", id)
            put("packageName", pkg)
            put("sourceName", sourceName)
            put("amount", amount)
            put("merchant", merchant)
            put("timestampMs", ts)
            put("rawTitle", rawTitle)
            put("rawText", rawText)
        }

        val added = DetectedTransactionStore.enqueueIfNew(this, item)
        if (!added) return

        val map = DetectedTransactionStore.jsonToMap(item)
        onTransactionDetected?.invoke(map)
        postRecordPromptNotification(id, sourceName, amount, merchant)
    }

    private fun extractMerchant(text: String, title: String): String {
        for (pattern in merchantPatterns) {
            val match = pattern.find(text) ?: pattern.find(title)
            if (match != null) {
                val candidate = match.groupValues[1]
                    .replace(Regex("\\s+"), " ")
                    .trim()
                    .replace(Regex("^[\\-:\\s]+|[\\-:\\.\\s]+$"), "")
                if (candidate.length >= 2 && !genericMerchantRegex.matches(candidate)) {
                    return candidate
                }
            }
        }
        return ""
    }

    private fun resolveSourceName(pkg: String, combined: String): String {
        supportedApps[pkg]?.let { return it }
        val lower = combined.lowercase(Locale.US)
        if ((lower.contains("touch") && lower.contains("go")) || Regex("\\btng\\b").containsMatchIn(lower)) {
            return "Touch 'n Go eWallet"
        }
        if (lower.contains("maybank") || lower.contains("mae") || lower.contains("m2u")) return "Maybank"
        if (lower.contains("cimb")) return "CIMB"
        if (lower.contains("public bank") || lower.contains("pbb")) return "Public Bank"
        if (lower.contains("rhb")) return "RHB"
        if (lower.contains("hong leong") || lower.contains("hlb")) return "Hong Leong Bank"
        if (lower.contains("gxbank")) return "GXBank"
        if (lower.contains("ambank")) return "AmBank"
        if (lower.contains("bank islam")) return "Bank Islam"
        if (lower.contains("uob")) return "UOB"
        if (lower.contains("ocbc")) return "OCBC"
        if (lower.contains("hsbc")) return "HSBC"
        return if (smsPackages.contains(pkg)) "Bank SMS" else "Bank / eWallet"
    }

    private fun postRecordPromptNotification(
        id: String,
        sourceName: String,
        amount: Double,
        merchant: String
    ) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Quick prompts to record detected TnG and bank transactions"
                }
                nm.createNotificationChannel(channel)
            }

            val launchIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_DETECTED_TRANSACTION_ID, id)
            }
            val notifId = 9000 + (id.hashCode() and 0x7FFF) % 500
            val pendingIntent = PendingIntent.getActivity(
                this,
                notifId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val formattedAmt = String.format(Locale.US, "%.2f", amount)
            val title = "Record RM $formattedAmt? ($sourceName)"
            val body = if (merchant.isNotEmpty()) {
                "$merchant • Tap to pick a category & save"
            } else {
                "Tap to pick a category and save in RMinder"
            }

            val notification = NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(pendingIntent)
                .build()

            nm.notify(notifId, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted yet; transaction remains queued in-app.
        } catch (_: Exception) {
        }
    }
}
