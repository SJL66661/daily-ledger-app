package com.example.daily_ledger

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

/**
 * 通知监听自动记账服务。
 * 仅在本机解析微信/支付宝的支付通知，提取金额/收支/商户/平台后写入本地待导入队列，
 * 不上传通知原文；Flutter 侧拉取队列并去重写入本地数据库。
 */
class AutoRecordService : NotificationListenerService() {

    companion object {
        const val PREF_QUEUE = "auto_record_queue"
        const val KEY_EVENTS = "events"
        const val PREF_CONFIG = "auto_record_config"
        const val KEY_ENABLED = "enabled"
        const val ACTION_NEW_EVENT = "com.example.daily_ledger.AUTO_RECORD_EVENT"

        const val PKG_WECHAT = "com.tencent.mm"
        const val PKG_ALIPAY = "com.eg.android.AlipayGphone"

        private val AMOUNT_YUAN = Regex("[¥￥]\\s*([0-9][0-9,]*(?:\\.[0-9]{1,2})?)")
        private val AMOUNT_YUAN_WORD = Regex("([0-9][0-9,]*(?:\\.[0-9]{1,2})?)\\s*元")
        private val INCOME_WORDS = listOf("收款", "到账", "收入", "退款", "转入", "红包", "入账", "已收")
        private val EXPENSE_WORDS = listOf("付款", "支付", "消费", "扣款", "支出", "转账", "已付")
        private val PAY_HINT_WORDS = listOf("支付", "付款", "消费", "到账", "收款", "退款", "扣款", "账单", "微信支付", "支付宝")
        private val NOISE_WORDS = listOf("验证码", "登录", "广告", "活动", "优惠", "提醒您", "安全", "抽奖", "领取红包")

        fun prefs(ctx: android.content.Context, name: String): SharedPreferences =
            ctx.getSharedPreferences(name, android.content.Context.MODE_PRIVATE)

        @Synchronized
        fun drain(ctx: android.content.Context): String {
            val sp = prefs(ctx, PREF_QUEUE)
            val json = sp.getString(KEY_EVENTS, "[]") ?: "[]"
            sp.edit().putString(KEY_EVENTS, "[]").apply()
            return json
        }

        fun setEnabled(ctx: android.content.Context, enabled: Boolean) {
            prefs(ctx, PREF_CONFIG).edit().putBoolean(KEY_ENABLED, enabled).apply()
        }

        fun isEnabled(ctx: android.content.Context): Boolean =
            prefs(ctx, PREF_CONFIG).getBoolean(KEY_ENABLED, true)

        fun isPermissionGranted(ctx: android.content.Context): Boolean {
            val enabled = android.provider.Settings.Secure.getString(
                ctx.contentResolver, "enabled_notification_listeners"
            ) ?: return false
            return enabled.contains(ctx.packageName)
        }

        fun md5(input: String): String {
            val bytes = MessageDigest.getInstance("MD5").digest(input.toByteArray())
            return bytes.joinToString("") { "%02x".format(it.toInt() and 0xff) }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val n = sbn ?: return
        val pkg = n.packageName ?: return
        val platform = when (pkg) {
            PKG_WECHAT -> "wechat"
            PKG_ALIPAY -> "alipay"
            else -> return // 只处理微信与支付宝
        }
        if (!prefs(this, PREF_CONFIG).getBoolean(KEY_ENABLED, true)) return

        val extras = n.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString() ?: ""
        val raw = listOf(title, text, bigText).filter { it.isNotBlank() }.joinToString(" ")
        if (raw.isBlank()) return
        if (NOISE_WORDS.any { raw.contains(it) }) return
        if (!PAY_HINT_WORDS.any { raw.contains(it) }) return

        val amountStr = AMOUNT_YUAN.find(raw)?.groupValues?.get(1)
            ?: AMOUNT_YUAN_WORD.find(raw)?.groupValues?.get(1)
            ?: return // 无金额，忽略
        val cents = try {
            val yuan = amountStr.replace(",", "").toDouble()
            Math.round(yuan * 100)
        } catch (_: Exception) {
            return
        }
        if (cents <= 0) return

        val type = when {
            INCOME_WORDS.any { raw.contains(it) } && !EXPENSE_WORDS.any { raw.contains(it) } -> "income"
            EXPENSE_WORDS.any { raw.contains(it) } -> "expense"
            else -> "expense"
        }

        val merchant = extractMerchant(raw, platform)
        val date = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
            .format(java.util.Date(System.currentTimeMillis()))
        val notifyKey = md5("$pkg|${n.key}|$cents|${n.postTime}")

        val obj = JSONObject().apply {
            put("notify_key", notifyKey)
            put("date", date)
            put("type", type)
            put("cents", cents)
            put("category", "其他")
            put("channel", if (platform == "wechat") "微信" else "支付宝")
            put("merchant", merchant)
            put("note", "自动记账")
            put("platform", platform)
            put("created_at", System.currentTimeMillis())
        }
        enqueue(obj)
        sendBroadcast(android.content.Intent(ACTION_NEW_EVENT).setPackage(packageName))
    }

    /** 从通知文本中提取商户名，提取不到则回退为平台名称 */
    private fun extractMerchant(raw: String, platform: String): String {
        var s = raw
        s = AMOUNT_YUAN.replace(s, " ")
        s = AMOUNT_YUAN_WORD.replace(s, " ")
        val dropWords = listOf(
            "微信支付", "支付宝", "支付成功", "付款成功", "已支付", "已付款",
            "消费", "支出", "收入", "收款", "到账", "退款", "扣款", "转账",
            "向", "给", "在", "的", "", " ", "：", ":", "，", ",", "。", ".",
            "账单", "通知", "元", "¥", "￥"
        )
        for (w in dropWords) {
            if (w.isNotEmpty()) s = s.replace(w, " ")
        }
        val cleaned = s.trim().replace(Regex("\\s+"), " ").take(24)
        return if (cleaned.length >= 2) cleaned
        else if (platform == "wechat") "微信支付" else "支付宝"
    }

    @Synchronized
    private fun enqueue(obj: JSONObject) {
        val sp = prefs(this, PREF_QUEUE)
        val arr = try {
            JSONArray(sp.getString(KEY_EVENTS, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        // 队列上限 300 条，防止无限增长
        if (arr.length() >= 300) arr.remove(0)
        arr.put(obj)
        sp.edit().putString(KEY_EVENTS, arr.toString()).apply()
    }
}
