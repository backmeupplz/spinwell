package com.borodutch.spinwell

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.core.content.pm.PackageInfoCompat

const val SUPPORT = "support@borodutch.com"

/** The *Send feedback* email (SPEC "Feedback"): ready to open as `mailto:`, or to copy when nothing opens it. */
class FeedbackMail(val subject: String, val body: String, val url: String, val text: String)

/** Only the app and the system, never the server, the user or anything from the library: no session goes in. */
fun feedbackMail(platform: String, version: String, build: String, os: String, device: String, language: String): FeedbackMail {
    val subject = "Spinwell feedback ($platform $version)"
    val details = listOf("App" to "Spinwell $platform $version ($build)", "System" to os, "Device" to device, "Language" to language)
        .filter { it.second.isNotBlank() }.joinToString("") { "${it.first}: ${it.second}\n" }
    val body = "\n\n--\n$details"
    val url = "mailto:$SUPPORT?subject=${encode(subject)}&body=${encode(body.replace("\n", "\r\n"))}"
    return FeedbackMail(subject, body, url, "To: $SUPPORT\nSubject: $subject\n\n$details")
}

/** Percent-encodes all but RFC 3986's unreserved characters (URLEncoder would write spaces as `+`). */
private fun encode(s: String) = s.toByteArray().joinToString("") { b ->
    val c = b.toInt() and 0xff
    if (c.toChar().let { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' || it in "-._~" }) c.toChar().toString() else "%%%02X".format(c)
}

/** Opens the mail app with the email filled in; with none, copies the address and details and says so. */
fun sendFeedback(ctx: Context) {
    val info = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
    val mail = feedbackMail(
        "Android", info.versionName.orEmpty(), PackageInfoCompat.getLongVersionCode(info).toString(), "Android ${Build.VERSION.RELEASE}",
        "${Build.MANUFACTURER} ${Build.MODEL}", java.util.Locale.getDefault().stripExtensions().toLanguageTag(),
    )
    val send = Intent(Intent.ACTION_SENDTO, Uri.parse(mail.url))
        .putExtra(Intent.EXTRA_SUBJECT, mail.subject).putExtra(Intent.EXTRA_TEXT, mail.body)
    try {
        ctx.startActivity(send)
    } catch (_: ActivityNotFoundException) {
        ctx.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Spinwell", mail.text))
        Toast.makeText(ctx, ctx.getString(R.string.feedback_copied), Toast.LENGTH_LONG).show()
    }
}
