package it.scado.scan

import android.content.Context
import android.util.Log
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

object BarcodeLookup {

    /**
     * Apre lo scanner di Google Play Services (non serve il permesso della
     * fotocamera). Ritorna il codice letto, o null se l'utente annulla.
     */
    suspend fun scan(context: Context): String? {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(
                Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8,
                Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E,
            )
            .enableAutoZoom()
            .build()
        return try {
            GmsBarcodeScanning.getClient(context, options).startScan().await()?.rawValue
        } catch (e: Exception) {
            Log.w("Barcode", "scan", e)
            null
        }
    }

    /** Il nome del prodotto secondo Open Food Facts (database libero e gratuito). */
    suspend fun productName(barcode: String): String? = withContext(Dispatchers.IO) {
        if (!barcode.all(Char::isDigit)) return@withContext null
        val url = URL(
            "https://world.openfoodfacts.org/api/v2/product/$barcode.json" +
                "?fields=product_name_it,product_name,generic_name_it,brands"
        )
        val conn = url.openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.setRequestProperty("User-Agent", "Scado/1.0 (Android)")
            if (conn.responseCode != 200) return@withContext null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(body)
            if (json.optInt("status") != 1) return@withContext null
            val p = json.optJSONObject("product") ?: return@withContext null
            val name = listOf("product_name_it", "product_name", "generic_name_it")
                .map { p.optString(it).trim() }
                .firstOrNull { it.isNotEmpty() }
                ?: return@withContext null
            val brand = p.optString("brands").split(',').firstOrNull()?.trim().orEmpty()
            val full = if (brand.isNotEmpty() && !name.contains(brand, ignoreCase = true)) "$name $brand" else name
            full.take(100)
        } catch (e: Exception) {
            Log.w("Barcode", "lookup", e)
            null
        } finally {
            conn.disconnect()
        }
    }
}
