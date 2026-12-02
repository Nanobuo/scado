package it.scado.data

import android.util.Log
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.tasks.await

/**
 * La "memoria" del frigo: ogni prodotto inserito almeno una volta, con quanto
 * durava e il suo codice a barre. Alimenta i suggerimenti.
 */
class CatalogRepository(private val db: FirebaseFirestore) {

    private fun col(hid: String) =
        db.collection("households").document(hid).collection("catalog")

    fun items(hid: String): Flow<List<CatalogItem>> = callbackFlow {
        val reg = col(hid).addSnapshotListener { snap, err ->
            if (err != null) {
                Log.w("CatalogRepo", "items", err)
                return@addSnapshotListener
            }
            trySend(snap?.documents?.mapNotNull { it.toCatalogItem() }?.sortedByDescending { it.count } ?: emptyList())
        }
        awaitClose { reg.remove() }
    }

    /** Ricorda un prodotto appena inserito. */
    fun remember(hid: String, name: String, durationDays: Int, barcode: String?) {
        val data = mutableMapOf<String, Any>(
            "name" to name.trim(),
            "lastDurationDays" to durationDays,
            "count" to FieldValue.increment(1),
            "updatedAt" to FieldValue.serverTimestamp(),
        )
        if (barcode != null) data["barcode"] = barcode
        col(hid).document(catalogKey(name)).set(data, SetOptions.merge())
    }

    fun rememberOpenedDays(hid: String, name: String, days: Int) {
        col(hid).document(catalogKey(name)).set(
            mapOf("name" to name.trim(), "openedDays" to days), SetOptions.merge()
        )
    }

    suspend fun findByBarcode(hid: String, barcode: String): CatalogItem? =
        col(hid).whereEqualTo("barcode", barcode).limit(1).get().await()
            .documents.firstOrNull()?.toCatalogItem()
}

private fun DocumentSnapshot.toCatalogItem(): CatalogItem? {
    val name = getString("name") ?: return null
    return CatalogItem(
        key = id,
        name = name,
        lastDurationDays = getLong("lastDurationDays")?.toInt(),
        count = getLong("count")?.toInt() ?: 0,
        barcode = getString("barcode"),
        openedDays = getLong("openedDays")?.toInt(),
    )
}

/** I prodotti del catalogo che corrispondono a ciò che si sta scrivendo. */
fun List<CatalogItem>.matching(query: String, limit: Int = 4): List<CatalogItem> {
    val q = query.trim().lowercase()
    if (q.isEmpty()) return emptyList()
    return asSequence()
        .filter { it.name.lowercase() != q }
        .filter { it.name.lowercase().contains(q) }
        .sortedWith(compareBy<CatalogItem> { !it.name.lowercase().startsWith(q) }.thenByDescending { it.count })
        .take(limit)
        .toList()
}
