package dev.neru.bare

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.hardware.biometrics.BiometricPrompt
import android.os.Bundle
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONObject
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.util.Base64

private const val ALIAS = "approve"
private const val CHANNEL = "approve"
private const val NOTE = 7
private val REQUEST = Regex("[0-9a-f]{64}")

object Approval {
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    fun publicKey(): String {
        val keys = store()
        if (!keys.containsAlias(ALIAS)) {
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").apply {
                initialize(
                    KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
                        .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                        .setDigests(KeyProperties.DIGEST_SHA256)
                        .setUserAuthenticationRequired(true)
                        .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                        .build(),
                )
            }.generateKeyPair()
        }
        return Base64.getEncoder().encodeToString(keys.getCertificate(ALIAS).publicKey.encoded)
    }

    fun signer(): Signature = Signature.getInstance("SHA256withECDSA").apply { initSign(store().getKey(ALIAS, null) as PrivateKey) }

    fun answer(context: Context, verdict: String, id: String, sig: String = "") {
        context.getSystemService(NotificationManager::class.java).cancel(NOTE)
        val body = JSONObject().put("id", id).put("sig", sig).toString().toByteArray()
        Thread { runCatching { Link.run(context.applicationContext, verdict, body) } }.start()
    }
}

class ApproveReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val request = runCatching { JSONObject(intent.getStringExtra("request").orEmpty()) }.getOrNull() ?: return
        val id = request.optString("id")
        if (!REQUEST.matches(id)) return
        val message = request.optString("message").take(300).ifBlank { "An app on the PC asks for administrator rights." }
        val action = request.optString("action").take(200)
        val notes = context.getSystemService(NotificationManager::class.java)
        notes.createNotificationChannel(NotificationChannel(CHANNEL, "PC approvals", NotificationManager.IMPORTANCE_HIGH))
        val open = Intent(context, Approve::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("id", id)
            .putExtra("message", message)
            .putExtra("action", action)
        notes.notify(
            NOTE,
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setContentTitle("Approve on the PC")
                .setContentText(message)
                .setStyle(Notification.BigTextStyle().bigText(if (action.isBlank()) message else "$message\n$action"))
                .setCategory(Notification.CATEGORY_CALL)
                .setTimeoutAfter(30_000)
                .setAutoCancel(true)
                .setContentIntent(PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                .build(),
        )
    }
}

class Approve : Activity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        val id = intent.getStringExtra("id").orEmpty()
        if (!REQUEST.matches(id)) return finish()
        val signer = runCatching { Approval.signer() }.getOrNull()
        if (signer == null) {
            Approval.answer(this, "deny", id)
            return finish()
        }
        BiometricPrompt.Builder(this)
            .setTitle("Approve on the PC")
            .setSubtitle(intent.getStringExtra("message").orEmpty())
            .setDescription(intent.getStringExtra("action").orEmpty())
            .setNegativeButton("Use password", mainExecutor) { _, _ ->
                Approval.answer(this, "deny", id)
                finish()
            }
            .build()
            .authenticate(
                BiometricPrompt.CryptoObject(signer),
                CancellationSignal(),
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        val signed = runCatching {
                            result.cryptoObject.signature!!.run {
                                update("approve:$id".toByteArray())
                                Base64.getEncoder().encodeToString(sign())
                            }
                        }.getOrNull()
                        if (signed == null) Approval.answer(this@Approve, "deny", id) else Approval.answer(this@Approve, "approve", id, signed)
                        finish()
                    }

                    override fun onAuthenticationError(code: Int, text: CharSequence) {
                        if (code != BiometricPrompt.BIOMETRIC_ERROR_CANCELED) Approval.answer(this@Approve, "deny", id)
                        finish()
                    }
                },
            )
    }
}
