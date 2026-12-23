package com.valufi.valufi_app

import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * Native Android Credential Manager bridge for `valufi/passkeys`.
 *
 * Accepts WebAuthn creation/request option maps from Flutter (matching Go backend
 * WebAuthn begin responses) and delegates to AndroidX Credential Manager.
 * Runtime passkey ceremonies require a production HTTPS RP ID with verified
 * Digital Asset Links (`/.well-known/assetlinks.json`).
 */
class MainActivity : FlutterFragmentActivity() {
    private val passkeyChannel = "valufi/passkeys"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val credentialManager = CredentialManager.create(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, passkeyChannel)
            .setMethodCallHandler { call, result ->
                val options = call.arguments as? Map<*, *>
                if (options == null || options.isEmpty()) {
                    result.error(
                        "INVALID_OPTIONS",
                        "Missing WebAuthn options payload.",
                        null,
                    )
                    return@setMethodCallHandler
                }

                when (call.method) {
                    "register" -> {
                        val requestJson = JSONObject(options).toString()
                        scope.launch {
                            try {
                                val request = CreatePublicKeyCredentialRequest(requestJson)
                                val response = credentialManager.createCredential(
                                    context = this@MainActivity,
                                    request = request,
                                )
                                if (response is CreatePublicKeyCredentialResponse) {
                                    result.success(
                                        mapOf("responseJson" to response.registrationResponseJson),
                                    )
                                } else {
                                    result.error(
                                        "UNEXPECTED_CREDENTIAL_TYPE",
                                        "Unexpected credential response type.",
                                        null,
                                    )
                                }
                            } catch (e: CreateCredentialCancellationException) {
                                result.error(
                                    "USER_CANCELLED",
                                    e.message ?: "Passkey registration was cancelled.",
                                    null,
                                )
                            } catch (e: CreateCredentialException) {
                                result.error(
                                    e.type,
                                    e.message ?: "Passkey registration failed.",
                                    null,
                                )
                            }
                        }
                    }

                    "authenticate" -> {
                        val requestJson = JSONObject(options).toString()
                        scope.launch {
                            try {
                                val option = GetPublicKeyCredentialOption(requestJson)
                                val request = GetCredentialRequest(listOf(option))
                                val response = credentialManager.getCredential(
                                    context = this@MainActivity,
                                    request = request,
                                )
                                val credential = response.credential
                                if (credential is PublicKeyCredential) {
                                    result.success(
                                        mapOf("responseJson" to credential.authenticationResponseJson),
                                    )
                                } else {
                                    result.error(
                                        "UNEXPECTED_CREDENTIAL_TYPE",
                                        "Unexpected credential assertion type.",
                                        null,
                                    )
                                }
                            } catch (e: GetCredentialCancellationException) {
                                result.error(
                                    "USER_CANCELLED",
                                    e.message ?: "Passkey authentication was cancelled.",
                                    null,
                                )
                            } catch (e: GetCredentialException) {
                                result.error(
                                    e.type,
                                    e.message ?: "Passkey authentication failed.",
                                    null,
                                )
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }
}
