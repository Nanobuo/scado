package it.scado.data

import android.util.Log
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow

/** Storico di cosa è stato mangiato e cosa buttato, per le statistiche. */
class EventRepository(private val db: FirebaseFirestore) {

    private fun col(hid: String) =
        db.collection("households").document(hid).collection("events")

    fun since(hid: String, fromEpochDay: Long): Flow<List<ConsumptionEvent>> = callbackFlow {
        val reg = col(hid).whereGreaterThanOrEqualTo("epochDay", fromEpochDay)
            .addSnapshotListener { snap, err ->
                if (err != null) {
                    Log.w("EventRepo", "since", err)
                    return@addSnapshotListener
                }
                trySend(
                    snap?.documents?.mapNotNull { d ->
                        val name = d.getString("name") ?: return@mapNotNull null
                        val outcome = Outcome.entries.firstOrNull { it.id == d.getString("outcome") }
                            ?: return@mapNotNull null
                        ConsumptionEvent(
                            d.id, name, d.getLong("quantity")?.toInt() ?: 1, outcome,
                            d.getLong("epochDay") ?: return@mapNotNull null,
                        )
                    } ?: emptyList()
                )
            }
        awaitClose { reg.remove() }
    }

    /** Ritorna l'id dell'evento, per poterlo annullare. */
    fun record(hid: String, name: String, quantity: Int, outcome: Outcome, epochDay: Long, userName: String): String {
        val doc = col(hid).document()
        doc.set(
            mapOf(
                "name" to name,
                "quantity" to quantity,
                "outcome" to outcome.id,
                "epochDay" to epochDay,
                "byName" to userName,
                "at" to FieldValue.serverTimestamp(),
            )
        )
        return doc.id
    }

    fun delete(hid: String, id: String) {
        col(hid).document(id).delete()
    }
}
