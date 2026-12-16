package com.shubhmangalmatrimony.app.data.auth

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class KeystoreRefreshTokenStore(context: Context) : RefreshTokenStore {
    private val file = AtomicFile(File(context.noBackupFilesDir, "member-refresh-v1"))

    override fun read(): String? {
        val encoded = try {
            file.readFully()
        } catch (missing: FileNotFoundException) {
            if (file.baseFile.exists()) throw missing
            return null
        }
        if (encoded.isEmpty()) return null
        val token = try {
            val key = existingKey()
            if (encoded.size <= IV_LENGTH + TAG_BITS / 8 || encoded[0] != VERSION || key == null) {
                null
            } else {
                val cipher = Cipher.getInstance(TRANSFORMATION)
                cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, encoded, 1, IV_LENGTH))
                cipher.doFinal(encoded, 1 + IV_LENGTH, encoded.size - 1 - IV_LENGTH).decodeToString()
                    .takeIf(String::isNotBlank)
            }
        } catch (_: GeneralSecurityException) {
            null
        }
        if (token == null) replace(null)
        return token
    }

    override fun replace(token: String?) {
        if (token == null) {
            // An atomic empty record survives interruption during logout.
            write(byteArrayOf())
            return
        }
        val record = try {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, existingKey() ?: createKey())
            check(cipher.iv.size == IV_LENGTH)
            byteArrayOf(VERSION) + cipher.iv + cipher.doFinal(token.encodeToByteArray())
        } catch (failure: GeneralSecurityException) {
            throw IOException("Cannot protect the local session", failure)
        }
        write(record)
    }

    private fun write(bytes: ByteArray) {
        val stream = file.startWrite()
        try {
            stream.write(bytes)
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (failure: IOException) {
            file.failWrite(stream)
            throw failure
        }
        if (!file.readFully().contentEquals(bytes)) throw IOException("Session write did not commit")
    }

    private fun existingKey(): SecretKey? = KeyStore.getInstance(PROVIDER).run {
        load(null)
        getKey(ALIAS, null) as? SecretKey
    }

    private fun createKey(): SecretKey = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).run {
        init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        generateKey()
    }

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val ALIAS = "member-refresh-v1"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val IV_LENGTH = 12
        const val TAG_BITS = 128
        const val VERSION: Byte = 1
    }
}
