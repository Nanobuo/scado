package it.scado.scan

import android.content.Context
import android.net.Uri
import android.util.Log
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.tasks.await
import java.time.LocalDate
import java.time.YearMonth

/** Legge la data di scadenza stampata sulla confezione da una foto. */
object DateReader {

    suspend fun read(context: Context, photo: Uri): LocalDate? {
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        return try {
            val text = recognizer.process(InputImage.fromFilePath(context, photo)).await().text
            findDate(text)
        } catch (e: Exception) {
            Log.w("DateReader", "ocr", e)
            null
        } finally {
            recognizer.close()
        }
    }

    private val months = mapOf(
        "gen" to 1, "jan" to 1, "feb" to 2, "mar" to 3, "apr" to 4, "mag" to 5, "may" to 5,
        "giu" to 6, "jun" to 6, "lug" to 7, "jul" to 7, "ago" to 8, "aug" to 8, "set" to 9,
        "sep" to 9, "ott" to 10, "oct" to 10, "nov" to 11, "dic" to 12, "dec" to 12,
    )

    // 31/12/2025, 31.12.25, 31-12-2025, 31 12 25
    private val dmy = Regex("""(?<!\d)(\d{1,2})\s?[./\-\s]\s?(\d{1,2})\s?[./\-\s]\s?(\d{4}|\d{2})(?!\d)""")
    // 31 DIC 2025, 31DIC25
    private val dMonY = Regex("""(?<!\d)(\d{1,2})\s?[./\-]?\s?([A-Za-z]{3})[A-Za-z]*\.?\s?[./\-]?\s?(\d{4}|\d{2})(?!\d)""")
    // 12/2025 (fine mese), tipico del "da consumarsi preferibilmente entro"
    private val my = Regex("""(?<![\d./\-])(\d{1,2})\s?[./\-]\s?(\d{4})(?!\d)""")
    // 31/12 senza anno
    private val dm = Regex("""(?<![\d./\-])(\d{1,2})\s?[./\-]\s?(\d{1,2})(?![\d./\-])""")

    /** Tra le date trovate sceglie la più vicina nel futuro (o di poco passata). */
    fun findDate(raw: String, today: LocalDate = LocalDate.now()): LocalDate? {
        val text = raw
        val found = mutableListOf<LocalDate>()

        fun year(y: String) = if (y.length == 2) 2000 + y.toInt() else y.toInt()
        fun add(d: Int, m: Int, y: Int) {
            runCatching { LocalDate.of(y, m, d) }.getOrNull()?.let(found::add)
        }

        dmy.findAll(text).forEach { add(it.groupValues[1].toInt(), it.groupValues[2].toInt(), year(it.groupValues[3])) }
        dMonY.findAll(text).forEach { m ->
            months[m.groupValues[2].lowercase().take(3)]?.let { add(m.groupValues[1].toInt(), it, year(m.groupValues[3])) }
        }
        if (found.isEmpty()) {
            my.findAll(text).forEach { m ->
                val month = m.groupValues[1].toInt()
                if (month in 1..12) {
                    runCatching { YearMonth.of(m.groupValues[2].toInt(), month).atEndOfMonth() }
                        .getOrNull()?.let(found::add)
                }
            }
        }
        if (found.isEmpty()) {
            dm.findAll(text).forEach { m ->
                val d = m.groupValues[1].toInt()
                val mo = m.groupValues[2].toInt()
                runCatching { LocalDate.of(today.year, mo, d) }.getOrNull()?.let { date ->
                    found += if (date.isBefore(today.minusDays(7))) date.plusYears(1) else date
                }
            }
        }
        val plausible = found.filter { !it.isBefore(today.minusDays(7)) && it.isBefore(today.plusYears(6)) }
        return plausible.minOrNull()
    }
}
