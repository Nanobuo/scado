package it.scado.data

import android.util.Log
import com.anthropic.client.okhttp.AnthropicOkHttpClient
import com.anthropic.core.JsonValue
import com.anthropic.errors.AnthropicServiceException
import com.anthropic.errors.UnauthorizedException
import com.anthropic.errors.PermissionDeniedException
import com.anthropic.errors.RateLimitException
import com.anthropic.models.messages.MessageCreateParams
import com.anthropic.models.messages.OutputConfig
import com.anthropic.models.messages.StopReason
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.Duration

data class Recipe(
    val title: String,
    val minutes: Int?,
    val uses: List<String>,
    val ingredients: List<String>,
    val steps: List<String>,
)

class RecipeException(message: String) : Exception(message)

/**
 * Ricette con quello che sta per scadere, chieste a Claude.
 *
 * La chiave API la inserisce un membro del frigo nelle impostazioni: sta in
 * households/{hid}/private/ai, leggibile solo dai membri, mai nell'APK.
 */
class RecipeRepository(private val db: FirebaseFirestore) {

    private fun keyDoc(hid: String) =
        db.collection("households").document(hid).collection("private").document("ai")

    fun apiKey(hid: String): Flow<String?> = callbackFlow {
        val reg = keyDoc(hid).addSnapshotListener { snap, err ->
            if (err != null) {
                Log.w("RecipeRepo", "key", err)
                trySend(null)
                return@addSnapshotListener
            }
            trySend(snap?.getString("anthropicKey")?.takeIf { it.isNotBlank() })
        }
        awaitClose { reg.remove() }
    }

    fun setApiKey(hid: String, key: String?) {
        if (key.isNullOrBlank()) keyDoc(hid).delete()
        else keyDoc(hid).set(mapOf("anthropicKey" to key.trim()))
    }

    suspend fun suggest(apiKey: String, expiring: List<Product>, others: List<Product>): List<Recipe> =
        withContext(Dispatchers.IO) {
            val client = AnthropicOkHttpClient.builder()
                .apiKey(apiKey)
                .timeout(Duration.ofSeconds(90))
                .build()
            try {
                val params = MessageCreateParams.builder()
                    .model("claude-opus-5-5")
                    .maxTokens(16000L)
                    // Idee di ricette: basta poco ragionamento, così è più rapido ed economico.
                    .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                    // Se la richiesta venisse rifiutata, il server riprova da solo con un altro modello.
                    .putAdditionalHeader("anthropic-beta", "server-side-fallback-2026-07-01")
                    .putAdditionalBodyProperty("fallbacks", JsonValue.from("default"))
                    .system(SYSTEM_PROMPT)
                    .addUserMessage(userPrompt(expiring, others))
                    .build()
                val message = client.messages().create(params)
                if (message.stopReason().orElse(null) == StopReason.REFUSAL) {
                    throw RecipeException("Claude non ha potuto rispondere a questa richiesta. Riprova.")
                }
                val text = message.content()
                    .mapNotNull { block -> block.text().orElse(null)?.text() }
                    .joinToString("")
                parse(text).ifEmpty { throw RecipeException("Nessuna ricetta nella risposta. Riprova.") }
            } catch (e: RecipeException) {
                throw e
            } catch (e: UnauthorizedException) {
                throw RecipeException("La chiave API non è valida: controllala nelle impostazioni.")
            } catch (e: PermissionDeniedException) {
                throw RecipeException("La chiave API non ha i permessi necessari.")
            } catch (e: RateLimitException) {
                throw RecipeException("Troppe richieste: riprova tra qualche istante.")
            } catch (e: AnthropicServiceException) {
                Log.w("RecipeRepo", "api", e)
                throw RecipeException("Il servizio delle ricette non risponde (${e.statusCode()}). Riprova più tardi.")
            } catch (e: Exception) {
                Log.w("RecipeRepo", "suggest", e)
                throw RecipeException("Connessione non riuscita. Sei online?")
            } finally {
                client.close()
            }
        }

    private fun userPrompt(expiring: List<Product>, others: List<Product>): String = buildString {
        appendLine("Prodotti che scadono presto (da usare per primi):")
        expiring.forEach { appendLine("- ${it.label} (${it.relativeExpiry()})") }
        if (others.isNotEmpty()) {
            appendLine()
            appendLine("Altro che c'è nel frigo, se serve:")
            others.forEach { appendLine("- ${it.label}") }
        }
    }

    private fun Product.relativeExpiry(): String {
        val d = expiryEpochDay - java.time.LocalDate.now().toEpochDay()
        val base = when {
            d < 0 -> "scaduto da ${-d} giorni"
            d == 0L -> "scade oggi"
            d == 1L -> "scade domani"
            else -> "scade tra $d giorni"
        }
        return if (isOpened) "$base, già aperto" else base
    }

    companion object {
        private val SYSTEM_PROMPT = """
            Sei il ricettario di Scado, un'app italiana che aiuta una famiglia a non sprecare cibo.
            Proponi 3 ricette casalinghe, semplici e veloci (al massimo 45 minuti), che usino
            soprattutto i prodotti che scadono prima. Si possono dare per scontati gli ingredienti
            base di una dispensa (olio, sale, pepe, pasta, riso, farina, uova, aglio, cipolla, spezie).
            Non usare prodotti già scaduti da più di due giorni, a meno che non siano a lunga
            conservazione: in quel caso non citarli.
            Scrivi in italiano. Rispondi solo con un oggetto JSON, senza testo prima o dopo, in questa forma:
            {"recipes":[{"title":"...","minutes":20,"uses":["prodotti del frigo usati"],
            "ingredients":["dose e ingrediente"],"steps":["passaggio breve"]}]}
        """.trimIndent()

        fun parse(text: String): List<Recipe> {
            val start = text.indexOf('{')
            val end = text.lastIndexOf('}')
            if (start < 0 || end <= start) return emptyList()
            return try {
                val arr = JSONObject(text.substring(start, end + 1)).optJSONArray("recipes") ?: return emptyList()
                (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    fun list(key: String) = o.optJSONArray(key)?.let { a ->
                        (0 until a.length()).mapNotNull { a.optString(it).takeIf(String::isNotBlank) }
                    } ?: emptyList()
                    val title = o.optString("title").takeIf { it.isNotBlank() } ?: return@mapNotNull null
                    Recipe(
                        title = title,
                        minutes = o.optInt("minutes", 0).takeIf { it > 0 },
                        uses = list("uses"),
                        ingredients = list("ingredients"),
                        steps = list("steps"),
                    )
                }
            } catch (e: Exception) {
                emptyList()
            }
        }
    }
}
