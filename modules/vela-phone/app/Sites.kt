package dev.neru.vela

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class Script(val origins: Set<String>, val source: String)

object Sites {
    private val HEADER = Regex("//\\s*==UserScript==.*?//\\s*==/UserScript==", RegexOption.DOT_MATCHES_ALL)
    private val RULE = Regex("//\\s*@(?:match|include)\\s+(\\S+)")
    private val TOKEN = Regex("\\{\\{(\\w+)\\}\\}")

    @Volatile var scripts: List<Script> = emptyList()
        private set

    @Volatile var version = 0
        private set

    fun load(context: Context, look: Look) {
        val names = context.assets.list("scripts").orEmpty().sorted()
        scripts = names.mapNotNull { name ->
            val text = context.assets.open("scripts/$name").bufferedReader().use { it.readText() }
            val header = HEADER.find(text)?.value ?: return@mapNotNull null
            val origins = RULE.findAll(header).flatMap { origins(it.groupValues[1]) }.toSet()
            if (origins.isEmpty()) return@mapNotNull null
            val body = TOKEN.replace(text) { String.format("#%06x", look.color(it.groupValues[1]) and 0xffffff) }
            Script(origins, "(function () {\nvar unsafeWindow = window;\n$body\n})();")
        }
        version++
    }

    private fun origins(pattern: String): List<String> {
        val scheme = pattern.substringBefore("://", "")
        val host = pattern.substringAfter("://").substringBefore('/')
        if (scheme.isEmpty() || host.isEmpty()) return emptyList()
        if (host == "*") return listOf("*")
        return (if (scheme == "*") listOf("https", "http") else listOf(scheme)).map { "$it://$host" }
    }
}

object Login {
    val forms = mapOf(
        "moodle.isep.ipp.pt" to listOf("form[action$='login/index.php'] input[name=username]", "form[action$='login/index.php'] input[name=password]", "form[action$='login/index.php'] input[type=submit]"),
        "portal.isep.ipp.pt" to listOf("#ContentPlaceHolderMain_txtLoginISEP", "#ContentPlaceHolderMain_txtPasswordISEP", "#ContentPlaceHolderMain_btLoginISEP"),
    )

    private const val ALIAS = "isep-login"

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(
                KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build(),
            )
        }.generateKey()
    }

    private fun prefs(context: Context) = context.getSharedPreferences("login", Context.MODE_PRIVATE)

    fun save(context: Context, user: String, password: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.doFinal(JSONObject().put("user", user).put("password", password).toString().toByteArray())
        prefs(context).edit()
            .putString("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString("data", Base64.encodeToString(sealed, Base64.NO_WRAP))
            .apply()
    }

    fun load(context: Context): Pair<String, String>? = runCatching {
        val prefs = prefs(context)
        val iv = Base64.decode(prefs.getString("iv", null)!!, Base64.NO_WRAP)
        val data = Base64.decode(prefs.getString("data", null)!!, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv)) }
        val json = JSONObject(String(cipher.doFinal(data)))
        json.getString("user") to json.getString("password")
    }.getOrNull()
}
