package it.scado.data

import android.util.Log
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow

/** La lista della spesa condivisa del frigo. */
class ShoppingRepository(private val db: FirebaseFirestore) {

    private fun col(hid: String) =
        db.collection("households").document(hid).collection("shopping")

    fun items(hid: String): Flow<List<ShoppingItem>> = callbackFlow {
        val reg = col(hid).orderBy("createdAt").addSnapshotListener { snap, err ->
            if (err != null) {
                Log.w("ShoppingRepo", "items", err)
                return@addSnapshotListener
            }
            trySend(
                snap?.documents?.mapNotNull { d ->
                    val name = d.getString("name") ?: return@mapNotNull null
                    ShoppingItem(
                        d.id, name,
                        d.getLong("quantity")?.toInt()?.coerceIn(1, MAX_QUANTITY) ?: 1,
                        d.getString("addedByName"),
                    )
                } ?: emptyList()
            )
        }
        awaitClose { reg.remove() }
    }

    /** Ritorna l'id della nuova voce (per poterla annullare). */
    fun add(hid: String, name: String, quantity: Int, userName: String): String {
        val doc = col(hid).document()
        doc.set(
            mapOf(
                "name" to name.trim(),
                "quantity" to quantity.coerceIn(1, MAX_QUANTITY),
                "addedByName" to userName,
                "createdAt" to FieldValue.serverTimestamp(),
            )
        )
        return doc.id
    }

    fun setQuantity(hid: String, id: String, quantity: Int) {
        col(hid).document(id).update("quantity", quantity.coerceIn(1, MAX_QUANTITY))
    }

    fun remove(hid: String, id: String) {
        col(hid).document(id).delete()
    }

    fun restore(hid: String, item: ShoppingItem) {
        col(hid).document(item.id).set(
            mapOf(
                "name" to item.name,
                "quantity" to item.quantity,
                "addedByName" to item.addedByName,
                "createdAt" to FieldValue.serverTimestamp(),
            )
        )
    }
}
