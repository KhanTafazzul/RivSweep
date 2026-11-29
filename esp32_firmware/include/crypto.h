#ifndef CRYPTO_H
#define CRYPTO_H

#include <Arduino.h>
#include <mbedtls/aes.h>
#include <mbedtls/base64.h>
#include <esp_random.h>
#include "config.h"

class BoatCrypto {
private:
    uint8_t key[32];
    bool enabled;

public:
    BoatCrypto() : enabled(DEFAULT_ENABLE_CRYPTO) {
        setKey(AES_PRE_SHARED_KEY);
    }

    void setKey(const char* psk) {
        memset(key, 0, 32);
        size_t len = strlen(psk);
        if (len > 32) len = 32;
        memcpy(key, psk, len);
    }

    void setEnabled(bool state) {
        enabled = state;
    }

    bool isEnabled() const {
        return enabled;
    }

    // Encrypts plaintext string:
    // 16-byte random IV -> PKCS7 pad -> AES-256-CBC -> Prepend IV -> Base64
    String encryptMessage(const String& plainText) {
        if (!enabled) {
            return plainText;
        }

        size_t plainLen = plainText.length();
        size_t padLen = 16 - (plainLen % 16);
        size_t paddedLen = plainLen + padLen;

        uint8_t* paddedInput = (uint8_t*)malloc(paddedLen);
        if (!paddedInput) return "";

        memcpy(paddedInput, plainText.c_str(), plainLen);
        for (size_t i = plainLen; i < paddedLen; i++) {
            paddedInput[i] = (uint8_t)padLen;
        }

        // Generate 16-byte cryptographically secure random IV
        uint8_t iv[16];
        esp_fill_random(iv, 16);

        // Keep a copy because mbedtls_aes_crypt_cbc modifies IV buffer
        uint8_t ivWork[16];
        memcpy(ivWork, iv, 16);

        uint8_t* cipherText = (uint8_t*)malloc(paddedLen);
        if (!cipherText) {
            free(paddedInput);
            return "";
        }

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        mbedtls_aes_setkey_enc(&aes, key, 256);
        mbedtls_aes_crypt_cbc(&aes, MBEDTLS_AES_ENCRYPT, paddedLen, ivWork, paddedInput, cipherText);
        mbedtls_aes_free(&aes);
        free(paddedInput);

        // Combine IV (16 bytes) + CipherText
        size_t totalPayloadLen = 16 + paddedLen;
        uint8_t* fullPayload = (uint8_t*)malloc(totalPayloadLen);
        if (!fullPayload) {
            free(cipherText);
            return "";
        }
        memcpy(fullPayload, iv, 16);
        memcpy(fullPayload + 16, cipherText, paddedLen);
        free(cipherText);

        // Base64 encode
        size_t base64Len = 0;
        mbedtls_base64_encode(NULL, 0, &base64Len, fullPayload, totalPayloadLen);
        char* base64Out = (char*)malloc(base64Len + 1);
        if (!base64Out) {
            free(fullPayload);
            return "";
        }

        mbedtls_base64_encode((unsigned char*)base64Out, base64Len + 1, &base64Len, fullPayload, totalPayloadLen);
        base64Out[base64Len] = '\0';
        free(fullPayload);

        String result = String(base64Out);
        free(base64Out);
        return result;
    }

    // Decrypts base64 frame:
    // Base64 decode -> extract IV -> AES-256-CBC decrypt -> remove PKCS7 pad -> UTF-8 JSON
    String decryptMessage(const String& payload) {
        if (!enabled) {
            return payload;
        }

        // Quick check if payload looks like raw JSON
        if (payload.startsWith("{") && payload.endsWith("}")) {
            return payload; // Gracefully accept unencrypted JSON in mixed bench setups
        }

        size_t inputLen = payload.length();
        size_t decodedLen = 0;
        // Estimate decoded size
        size_t estLen = (inputLen * 3) / 4 + 4;
        uint8_t* rawDecoded = (uint8_t*)malloc(estLen);
        if (!rawDecoded) return "";

        int ret = mbedtls_base64_decode(rawDecoded, estLen, &decodedLen, (const unsigned char*)payload.c_str(), inputLen);
        if (ret != 0 || decodedLen < 32) { // Minimum 16 bytes IV + 16 bytes ciphertext block
            free(rawDecoded);
            return "";
        }

        uint8_t iv[16];
        memcpy(iv, rawDecoded, 16);

        size_t cipherLen = decodedLen - 16;
        if (cipherLen % 16 != 0) {
            free(rawDecoded);
            return "";
        }

        uint8_t* plainBuffer = (uint8_t*)malloc(cipherLen + 1);
        if (!plainBuffer) {
            free(rawDecoded);
            return "";
        }

        mbedtls_aes_context aes;
        mbedtls_aes_init(&aes);
        mbedtls_aes_setkey_dec(&aes, key, 256);
        mbedtls_aes_crypt_cbc(&aes, MBEDTLS_AES_DECRYPT, cipherLen, iv, rawDecoded + 16, plainBuffer);
        mbedtls_aes_free(&aes);
        free(rawDecoded);

        // Remove PKCS7 padding
        uint8_t padVal = plainBuffer[cipherLen - 1];
        if (padVal > 0 && padVal <= 16) {
            bool validPad = true;
            for (size_t i = 0; i < padVal; i++) {
                if (plainBuffer[cipherLen - 1 - i] != padVal) {
                    validPad = false;
                    break;
                }
            }
            if (validPad) {
                plainBuffer[cipherLen - padVal] = '\0';
                String result = String((char*)plainBuffer);
                free(plainBuffer);
                return result;
            }
        }

        free(plainBuffer);
        return "";
    }
};

extern BoatCrypto crypto;

#endif // CRYPTO_H
