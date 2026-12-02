package it.scado.data

data class Product(
    val id: String,
    val name: String,
    /** Data di scadenza come giorni dall'epoch (LocalDate.toEpochDay), indipendente dal fuso. */
    val expiryEpochDay: Long,
    /** Quanti giorni prima della scadenza avvisare (0 = il giorno stesso). */
    val reminderDays: List<Int>,
    val addedBy: String?,
    val addedByName: String?,
    /** Quante confezioni uguali, con la stessa scadenza (es. 2 mozzarelle). */
    val quantity: Int = 1,
    /** Giorno in cui è stato aperto, se aperto. */
    val openedEpochDay: Long? = null,
    val barcode: String? = null,
) {
    val isOpened: Boolean get() = openedEpochDay != null

    /** "Mozzarella" oppure "2× Mozzarella". */
    val label: String get() = productLabel(name, quantity)
}

fun productLabel(name: String, quantity: Int): String =
    if (quantity > 1) "$quantity× $name" else name

const val MAX_QUANTITY = 99

/** Un "frigo": il database condiviso di un nucleo familiare. */
data class Household(
    val id: String,
    val name: String,
    val members: List<String>,
    val memberNames: Map<String, String>,
    val inviteCode: String,
)

data class UserProfile(
    val uid: String,
    val displayName: String?,
    val householdId: String?,
)

enum class ThemeMode(val label: String) {
    SYSTEM("Sistema"),
    LIGHT("Chiaro"),
    DARK("Scuro"),
}

data class AppSettings(
    val defaultReminderDays: Set<Int> = setOf(3, 1, 0),
    val notifyHour: Int = 9,
    val notifyMinute: Int = 0,
    val themeMode: ThemeMode = ThemeMode.SYSTEM,
    /** Una notifica al giorno con il riepilogo di cosa scade. */
    val dailySummary: Boolean = false,
    /** Quando finisce l'ultima confezione, il prodotto va nella lista della spesa. */
    val autoAddToList: Boolean = true,
)

/** Una voce della lista della spesa condivisa. */
data class ShoppingItem(
    val id: String,
    val name: String,
    val quantity: Int,
    val addedByName: String?,
) {
    val label: String get() = productLabel(name, quantity)
}

/**
 * Ciò che il frigo ricorda di un prodotto già inserito: serve per i
 * suggerimenti mentre si scrive e per proporre la scadenza.
 */
data class CatalogItem(
    val key: String,
    val name: String,
    /** Quanti giorni durava l'ultima volta (scadenza - giorno di inserimento). */
    val lastDurationDays: Int?,
    val count: Int,
    val barcode: String?,
    /** Quanti giorni dura una volta aperto, se l'abbiamo già aperto. */
    val openedDays: Int?,
)

enum class Outcome(val id: String) { EATEN("eaten"), WASTED("wasted") }

/** "Mangiato" o "buttato": serve per le statistiche. */
data class ConsumptionEvent(
    val id: String,
    val name: String,
    val quantity: Int,
    val outcome: Outcome,
    val epochDay: Long,
)

/** Chiave del catalogo: il nome normalizzato, così "Latte " e "latte" coincidono. */
fun catalogKey(name: String): String =
    name.trim().lowercase().replace(Regex("[^\\p{L}\\p{N}]+"), "_").trim('_').take(80).ifEmpty { "_" }
