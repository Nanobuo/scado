package it.scado.data

import android.util.Log
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.tasks.await

/**
 * Prodotti di un frigo. Le scritture non attendono il server: Firestore le
 * salva subito in locale e le sincronizza appena c'è rete.
 */
class ProductRepository(private val db: FirebaseFirestore) {

    private fun col(hid: String) =
        db.collection("households").document(hid).collection("products")

    fun products(hid: String): Flow<List<Product>> = callbackFlow {
        val reg = col(hid).orderBy("expiryEpochDay").addSnapshotListener { snap, err ->
            if (err != null) {
                Log.w("ProductRepo", "products", err)
                return@addSnapshotListener
            }
            trySend(snap?.documents?.mapNotNull { it.toProduct() } ?: emptyList())
        }
        awaitClose { reg.remove() }
    }

    suspend fun fetchOnce(hid: String): List<Product> =
        col(hid).get().await().documents.mapNotNull { it.toProduct() }

    fun add(
        hid: String,
        name: String,
        expiryEpochDay: Long,
        reminderDays: Collection<Int>,
        quantity: Int,
        uid: String,
        userName: String,
        barcode: String? = null,
        openedEpochDay: Long? = null,
    ) {
        val data = mutableMapOf<String, Any>(
            "name" to name,
            "expiryEpochDay" to expiryEpochDay,
            "reminderDays" to reminderDays.distinct().sorted(),
            "quantity" to quantity,
            "addedBy" to uid,
            "addedByName" to userName,
            "createdAt" to FieldValue.serverTimestamp(),
        )
        if (barcode != null) data["barcode"] = barcode
        if (openedEpochDay != null) data["openedEpochDay"] = openedEpochDay
        col(hid).document().set(data)
    }

    /** Segna il prodotto come aperto: la nuova scadenza è quella "da aperto". */
    fun markOpened(hid: String, id: String, openedEpochDay: Long, newExpiryEpochDay: Long) {
        col(hid).document(id).update(
            mapOf("openedEpochDay" to openedEpochDay, "expiryEpochDay" to newExpiryEpochDay)
        )
    }

    fun update(
        hid: String,
        id: String,
        name: String,
        expiryEpochDay: Long,
        reminderDays: Collection<Int>,
        quantity: Int,
    ) {
        col(hid).document(id).update(
            mapOf(
                "name" to name,
                "expiryEpochDay" to expiryEpochDay,
                "reminderDays" to reminderDays.distinct().sorted(),
                "quantity" to quantity,
            )
        )
    }

    fun setQuantity(hid: String, id: String, quantity: Int) {
        col(hid).document(id).update("quantity", quantity)
    }

    fun delete(hid: String, id: String) {
        col(hid).document(id).delete()
    }

    fun restore(hid: String, p: Product) {
        val data = mutableMapOf<String, Any?>(
            "name" to p.name,
            "expiryEpochDay" to p.expiryEpochDay,
            "reminderDays" to p.reminderDays,
            "quantity" to p.quantity,
            "addedBy" to p.addedBy,
            "addedByName" to p.addedByName,
            "createdAt" to FieldValue.serverTimestamp(),
        )
        if (p.barcode != null) data["barcode"] = p.barcode
        if (p.openedEpochDay != null) data["openedEpochDay"] = p.openedEpochDay
        col(hid).document(p.id).set(data)
    }
}

private fun DocumentSnapshot.toProduct(): Product? {
    val name = getString("name") ?: return null
    val expiry = getLong("expiryEpochDay") ?: return null
    val reminders = (get("reminderDays") as? List<*>)
        ?.mapNotNull { (it as? Number)?.toInt() }
        ?: emptyList()
    // I prodotti salvati prima che esistesse la quantità valgono 1.
    val quantity = getLong("quantity")?.toInt()?.coerceIn(1, MAX_QUANTITY) ?: 1
    return Product(
        id, name, expiry, reminders, getString("addedBy"), getString("addedByName"), quantity,
        openedEpochDay = getLong("openedEpochDay"),
        barcode = getString("barcode"),
    )
}
