package com.darmalton.courier

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Private AES-GCM records. The refresh credential and retries use different keys. */
internal class RecoveryStore(context: Context, private val alias: String = "dispatch_retry_v1") {
    private val data = context.getSharedPreferences(alias, Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            ).setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    fun erase() {
        // Destroying the key makes an interrupted preferences deletion harmless.
        try {
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (store.containsAlias(alias)) store.deleteEntry(alias)
        } finally {
            check(data.edit().clear().commit())
        }
    }

    fun update(scope: String, value: String?, read: Boolean): String? {
        require(scope.length in 64..512)
        val address = MessageDigest.getInstance("SHA-256").digest(scope.toByteArray())
        val id = Base64.encodeToString(address, Base64.NO_WRAP)
        if (read) {
            val text = data.getString(id, null) ?: return null
            val payload = Base64.decode(text, Base64.NO_WRAP)
            require(payload.size in 29..8240)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, payload, 0, 12))
            cipher.updateAAD(address)
            return try {
                String(cipher.doFinal(payload, 12, payload.size - 12), Charsets.UTF_8)
            } catch (_: javax.crypto.AEADBadTagException) {
                // A replaced key or corrupt record cannot authorize any retry.
                // Report an invalid record so the app refreshes from the server.
                "{}"
            }
        }
        if (value == null) {
            check(data.edit().remove(id).commit())
            return null
        }
        val raw = value.toByteArray()
        require(raw.size in 1..8192)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD(address)
        check(cipher.iv.size == 12)
        val payload = Base64.encodeToString(cipher.iv + cipher.doFinal(raw), Base64.NO_WRAP)
        check(data.edit().putString(id, payload).commit())
        return null
    }
}
