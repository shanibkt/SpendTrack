package com.spendtrack.app

import android.content.Context
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.roundToLong

/**
 * Lightweight native mirror of SmsParserEngine for instant background/killed-app
 * notifications before Flutter UI resumes and persists into SQLite.
 */
object NativeSmsParser {
    data class NativeParsedTx(
        val title: String,
        val message: String
    )

    private val amountRegex = Regex(
        """(?:INR\.?|Rs\.?|₹)\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    )

    private val amountAfterActionRegex = Regex(
        """(?:debited|credited|spent|paid|deducted|withdrawn|sent|transferred)\s+(?:by|for|with|of|amount)?\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    )

    private val balanceRegex = Regex(
        """(?:Avl\.?\s*Bal(?:ance)?|Available\s*Bal(?:ance)?|Clear\s*Bal(?:ance)?|Bal(?:ance)?)(?:\s+(?:in|of|for)\s+[^.\n]{1,40}?)?\s*(?:is|:)?\s*(?:INR\.?|Rs\.?|₹)\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    )

    private val merchantRegex = Regex(
        """(?:to|at|towards|for|via\s+UPI\s+to|from)\s+([A-Za-z0-9&.\-\s@]{2,38}?)(?=\s*(?:;|\.(?:\s|$)|,|on\s+|via\s+|Ref|UPI|UTR|Avl|Bal|Info|\n|$))""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    )

    private val vpaRegex = Regex("""\b([a-zA-Z0-9._-]{2,24})@[a-zA-Z]{2,14}\b""")

    private val defaultSenderCodes = listOf(
        "HDFCBK", "ICICIB", "SBIINB", "SBIPSG", "SBIUPI", "CBSSBI", "ATMSBI", "SBICRD",
        "AXISBK", "KOTAKB", "INDUSB", "YESBNK", "PAYTMB", "IDFCFB", "CANBNK", "BOFTXT",
        "BOBSMS", "BARODA", "BOBTXN", "PNBSMS", "UNIONB", "FEDBNK", "IDBIBK", "IOBCHN",
        "UCOBNK", "MAHABK", "CENTBK", "SIBSMS", "RBLBNK", "AUBANK", "BANDHN", "AIRBNK",
        "JIOPAY", "IPPB"
    )

    private val ignoreKeywords = listOf(
        "otp", "one time password", "verification code", "do not share",
        "congratulations", "pre-approved", "apply now", "offer valid",
        "upgrade to", "cashback offer", "declined", "failed", "unsuccessful",
        "pending", "on hold", "due date", "minimum due", "total due",
        "bill generated", "bill is generated", "is generated", "statement generated",
        "mandate setup", "no debit made"
    )

    private val refundKeywords = listOf(
        "refund", "refunded", "reversed", "reversal", "credited back", "cashback credited"
    )

    private val transferKeywords = listOf(
        "self transfer", "own account", "self account", "transferred to",
        "wallet load", "credit card bill", "cc bill", "card bill payment",
        "payment towards credit card", "towards your credit card"
    )

    private val creditKeywords = listOf(
        "credited", "credit", "cr", "received", "deposited", "salary", "neft cr"
    )

    private val debitKeywords = listOf(
        "debited", "debit", "dr", "spent", "paid", "deducted", "withdrawn", "sent",
        "purchase", "transferred"
    )

    fun parseForNotification(context: Context, sender: String, body: String): NativeParsedTx? {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val autoTracking = prefs.getBoolean("flutter.auto_tracking_enabled", true)
        if (!autoTracking) return null

        val lower = body.lowercase(Locale.ROOT)
        for (kw in ignoreKeywords) {
            if (containsPhrase(lower, kw)) return null
        }

        val senderUpper = sender.uppercase(Locale.ROOT)
        val knownSender = defaultSenderCodes.any { senderUpper.contains(it) }
        val looksFinancial = lower.contains("a/c") ||
            lower.contains("acct") ||
            lower.contains("account") ||
            lower.contains("card") ||
            lower.contains("upi") ||
            lower.contains("inr") ||
            lower.contains("rs.") ||
            lower.contains("rs ") ||
            lower.contains("rs:") ||
            body.contains("₹") ||
            lower.contains("imps") ||
            lower.contains("neft") ||
            lower.contains("rtgs")

        if (!knownSender && !looksFinancial) return null

        val balMatch = balanceRegex.find(body)
        val bodyWithoutBalance = if (balMatch != null) {
            body.replaceFirst(balMatch.value, " ")
        } else {
            body
        }

        val amountMatch = amountRegex.find(bodyWithoutBalance)
            ?: amountAfterActionRegex.find(bodyWithoutBalance)
            ?: return null

        val amount = amountMatch.groupValues[1].replace(",", "").toDoubleOrNull() ?: return null
        if (amount <= 0.0) return null

        val detectRefunds = prefs.getBoolean("flutter.detect_refunds", true)
        val detectTransfers = prefs.getBoolean("flutter.detect_transfers", true)

        val isIncome: Boolean
        val actionLabel: String
        when {
            anyWord(lower, refundKeywords) -> {
                isIncome = true
                actionLabel = if (detectRefunds) "refunded" else "credited"
            }
            anyWord(lower, transferKeywords) -> {
                isIncome = false
                actionLabel = if (detectTransfers) "transferred" else "debited"
            }
            anyWord(lower, debitKeywords) -> {
                isIncome = false
                actionLabel = "debited"
            }
            anyWord(lower, creditKeywords) -> {
                isIncome = true
                actionLabel = "credited"
            }
            else -> return null
        }

        val merchant = extractMerchant(body)
        val currencyFormat = prefs.getString("flutter.currency_format", "indian") ?: "indian"
        val formattedAmount = formatInr(amount, currencyFormat == "intl")
        val title = if (merchant != null) {
            merchant
        } else if (isIncome) {
            "Amount Credited"
        } else {
            "Amount Debited"
        }
        return NativeParsedTx(
            title = title,
            message = "$formattedAmount $actionLabel"
        )
    }

    private fun extractMerchant(body: String): String? {
        for (match in merchantRegex.findAll(body)) {
            val candidate = match.groupValues[1].trim()
            if (!isInvalidMerchant(candidate)) {
                val cleaned = if (candidate.contains("@")) {
                    candidate.substringBefore("@").replace(".", " ")
                } else {
                    candidate
                }
                return titleCase(cleaned)
            }
        }
        val vpa = vpaRegex.find(body)
        if (vpa != null) {
            return titleCase(vpa.groupValues[1].replace(".", " "))
        }
        return null
    }

    private fun isInvalidMerchant(candidate: String): Boolean {
        val lower = candidate.lowercase(Locale.ROOT).trim()
        if (lower.isEmpty()) return true
        if (Regex("""^(a/c|acct|account|card|xx|\*+|\d+)""", RegexOption.IGNORE_CASE).containsMatchIn(candidate)) {
            return true
        }
        if (Regex("""\b(a/c|acct|account|card|bank)\b""", RegexOption.IGNORE_CASE).containsMatchIn(candidate)) {
            return true
        }
        val invalid = listOf(
            "help", "helpline", "helpdesk", "support", "customer care", "care",
            "toll free", "tollfree", "info", "query", "queries", "transaction",
            "txn", "alert", "sms", "message", "bank", "branch", "atm", "pos"
        )
        return invalid.any {
            lower == it || lower.startsWith("$it ") || lower.endsWith(" $it")
        }
    }

    private fun titleCase(input: String): String {
        return input.split(Regex("""\s+"""))
            .filter { it.isNotEmpty() }
            .joinToString(" ") { w ->
                if (w.length <= 2) w.uppercase(Locale.ROOT)
                else w[0].uppercaseChar() + w.substring(1).lowercase(Locale.ROOT)
            }
    }

    private fun anyWord(text: String, keywords: List<String>): Boolean =
        keywords.any { containsPhrase(text, it) }

    private fun containsPhrase(text: String, phrase: String): Boolean {
        val escaped = Regex.escape(phrase)
        return Regex("""\b$escaped\b""", RegexOption.IGNORE_CASE).containsMatchIn(text)
    }

    private fun formatInr(amount: Double, intl: Boolean): String {
        val paise = (amount * 100.0).roundToLong()
        val hasFraction = (paise % 100L) != 0L
        val locale = if (intl) Locale.US else Locale("en", "IN")
        val formatter = NumberFormat.getNumberInstance(locale).apply {
            minimumFractionDigits = if (hasFraction) 2 else 0
            maximumFractionDigits = if (hasFraction) 2 else 0
        }
        return "₹${formatter.format(paise / 100.0)}"
    }
}
