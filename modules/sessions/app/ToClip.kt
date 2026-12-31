package dev.neru.sessions

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle

class ToClip : Activity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        val uri = intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        val share = Intent(Intent.ACTION_SEND)
            .setClassName("dev.neru.bare", "dev.neru.bare.ToClip")
            .setType(intent.type)
            .putExtra(Intent.EXTRA_TEXT, intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString())
        if (uri != null) {
            share.putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            share.clipData = ClipData.newRawUri(null, uri)
        }
        runCatching { startActivity(share) }
        finish()
    }
}
