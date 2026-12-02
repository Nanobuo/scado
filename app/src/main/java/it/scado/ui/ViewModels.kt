package it.scado.ui

import android.app.Application
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import it.scado.AppContainer
import it.scado.data.AppSettings
import it.scado.data.CatalogItem
import it.scado.data.ConsumptionEvent
import it.scado.data.Household
import it.scado.data.MAX_QUANTITY
import it.scado.data.Outcome
import it.scado.data.Product
import it.scado.data.Recipe
import it.scado.data.RecipeException
import it.scado.data.ShoppingItem
import it.scado.data.ThemeMode
import it.scado.data.catalogKey
import it.scado.notify.DailySummaryWorker
import it.scado.scan.BarcodeLookup
import it.scado.util.Dates
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import it.scado.notify.ReminderScheduler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.LocalDate

sealed interface SessionState {
    data object Loading : SessionState
    data object SignedOut : SessionState
    data class NoHousehold(val uid: String, val userName: String, val email: String?) : SessionState
    data class Ready(
        val uid: String,
        val userName: String,
        val email: String?,
        val householdId: String,
    ) : SessionState
}

sealed interface RecipeState {
    data object Idle : RecipeState
    data object Loading : RecipeState
    data class Done(val recipes: List<Recipe>) : RecipeState
    data class Error(val message: String) : RecipeState
}

/** Decide quale schermata mostrare: accesso, scelta del frigo, oppure l'app. */
@OptIn(ExperimentalCoroutinesApi::class)
class SessionViewModel(c: AppContainer) : ViewModel() {
    val state: StateFlow<SessionState> = c.authRepo.authState()
        .flatMapLatest { user ->
            if (user == null) flowOf(SessionState.SignedOut)
            else c.householdRepo.userProfile(user.uid).map { profile ->
                val name = profile?.displayName ?: user.displayName
                    ?: user.email?.substringBefore('@') ?: "Io"
                val hid = profile?.householdId
                if (hid == null) SessionState.NoHousehold(user.uid, name, user.email)
                else SessionState.Ready(user.uid, name, user.email, hid)
            }
        }
        .stateIn(viewModelScope, SharingStarted.Eagerly, SessionState.Loading)
}

/** Tutto ciò che riguarda il frigo corrente; vive finché si è dentro il frigo. */
class FridgeViewModel(
    private val app: Application,
    private val c: AppContainer,
    val session: SessionState.Ready,
) : ViewModel() {
    private val hid = session.householdId

    private val _userName = MutableStateFlow(session.userName)
    val userName: StateFlow<String> = _userName.asStateFlow()

    /** Il nome può cambiare (anche da un altro telefono): lo aggiorna la sessione. */
    fun onUserNameChanged(name: String) {
        _userName.value = name
    }

    val products: StateFlow<List<Product>?> = c.productRepo.products(hid)
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    val household: StateFlow<Household?> = c.householdRepo.household(hid)
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    val settings: StateFlow<AppSettings> = c.settingsRepo.settings
        .stateIn(viewModelScope, SharingStarted.Eagerly, AppSettings())

    val shopping: StateFlow<List<ShoppingItem>?> = c.shoppingRepo.items(hid)
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    val catalog: StateFlow<List<CatalogItem>> = c.catalogRepo.items(hid)
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    /** Mangiato/buttato degli ultimi sei mesi, per le statistiche. */
    val events: StateFlow<List<ConsumptionEvent>?> =
        c.eventRepo.since(hid, Dates.today().withDayOfMonth(1).minusMonths(5).toEpochDay())
            .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    val apiKey: StateFlow<String?> = c.recipeRepo.apiKey(hid)
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    private val _recipes = MutableStateFlow<RecipeState>(RecipeState.Idle)
    val recipes: StateFlow<RecipeState> = _recipes.asStateFlow()

    init {
        // Il riepilogo quotidiano segue l'interruttore e l'orario delle notifiche.
        viewModelScope.launch {
            c.settingsRepo.settings
                .map { Triple(it.dailySummary, it.notifyHour, it.notifyMinute) }
                .distinctUntilChanged()
                .collect { DailySummaryWorker.schedule(app, settings.value.copy(
                    dailySummary = it.first, notifyHour = it.second, notifyMinute = it.third)) }
        }
        // Ogni volta che cambiano i prodotti (anche per mano dell'altro membro)
        // o le preferenze, riprogrammo le notifiche su questo telefono.
        viewModelScope.launch(Dispatchers.IO) {
            combine(products.filterNotNull(), c.settingsRepo.settings) { p, s -> p to s }
                .collectLatest { (p, s) -> runCatching { ReminderScheduler.sync(app, hid, p, s) } }
        }
    }

    fun addProduct(name: String, date: LocalDate, reminders: Set<Int>, quantity: Int, barcode: String? = null) {
        c.productRepo.add(hid, name, date.toEpochDay(), reminders, quantity, session.uid, _userName.value, barcode)
        c.catalogRepo.remember(hid, name, (date.toEpochDay() - Dates.today().toEpochDay()).toInt(), barcode)
        // Comprato: se era nella lista della spesa lo tolgo.
        shopping.value?.firstOrNull { catalogKey(it.name) == catalogKey(name) }?.let {
            c.shoppingRepo.remove(hid, it.id)
        }
    }

    /** Quanto dura di solito: la scadenza da proporre per un prodotto già visto. */
    fun suggestedDate(item: CatalogItem): LocalDate? =
        item.lastDurationDays?.takeIf { it in 0..3650 }?.let { Dates.today().plusDays(it.toLong()) }

    data class BarcodeResult(val name: String?, val date: LocalDate?)

    suspend fun lookupBarcode(code: String): BarcodeResult {
        val known = runCatching { c.catalogRepo.findByBarcode(hid, code) }.getOrNull()
            ?: catalog.value.firstOrNull { it.barcode == code }
        if (known != null) return BarcodeResult(known.name, suggestedDate(known))
        val name = BarcodeLookup.productName(code)
        val fromName = name?.let { n -> catalog.value.firstOrNull { it.key == catalogKey(n) } }
        return BarcodeResult(name, fromName?.let(::suggestedDate))
    }

    /**
     * Mangiato o buttato: toglie una confezione e lo segna nelle statistiche.
     * Ritorna l'azione che annulla tutto.
     */
    fun consume(p: Product, outcome: Outcome): () -> Unit {
        val eventId = c.eventRepo.record(hid, p.name, 1, outcome, Dates.today().toEpochDay(), _userName.value)
        var listItemId: String? = null
        if (p.quantity > 1) {
            c.productRepo.setQuantity(hid, p.id, p.quantity - 1)
        } else {
            c.productRepo.delete(hid, p.id)
            val alreadyListed = shopping.value?.any { catalogKey(it.name) == catalogKey(p.name) } == true
            val stillInFridge = products.value?.any { it.id != p.id && catalogKey(it.name) == catalogKey(p.name) } == true
            if (settings.value.autoAddToList && !alreadyListed && !stillInFridge) {
                listItemId = c.shoppingRepo.add(hid, p.name, 1, _userName.value)
            }
        }
        return {
            c.eventRepo.delete(hid, eventId)
            listItemId?.let { c.shoppingRepo.remove(hid, it) }
            if (p.quantity > 1) c.productRepo.setQuantity(hid, p.id, p.quantity) else c.productRepo.restore(hid, p)
        }
    }

    /**
     * "L'ho aperto": la scadenza diventa quella da aperto (se arriva prima).
     * Con più confezioni se ne apre una sola, che diventa un prodotto a sé.
     */
    fun markOpened(p: Product, days: Int) {
        val today = Dates.today().toEpochDay()
        val newExpiry = minOf(p.expiryEpochDay, today + days)
        if (p.quantity > 1) {
            c.productRepo.setQuantity(hid, p.id, p.quantity - 1)
            c.productRepo.add(
                hid, p.name, newExpiry, p.reminderDays.filter { it <= days }.ifEmpty { listOf(0) },
                1, session.uid, _userName.value, p.barcode, openedEpochDay = today,
            )
        } else {
            c.productRepo.markOpened(hid, p.id, today, newExpiry)
        }
        c.catalogRepo.rememberOpenedDays(hid, p.name, days)
    }

    fun openedDaysFor(p: Product): Int? = catalog.value.firstOrNull { it.key == catalogKey(p.name) }?.openedDays

    // --- Lista della spesa ---

    fun addToList(name: String, quantity: Int = 1) {
        val n = name.trim()
        if (n.isEmpty()) return
        val existing = shopping.value?.firstOrNull { catalogKey(it.name) == catalogKey(n) }
        if (existing != null) {
            c.shoppingRepo.setQuantity(hid, existing.id, (existing.quantity + quantity).coerceAtMost(MAX_QUANTITY))
        } else {
            c.shoppingRepo.add(hid, n, quantity, _userName.value)
        }
    }

    fun removeFromList(item: ShoppingItem) = c.shoppingRepo.remove(hid, item.id)

    fun restoreListItem(item: ShoppingItem) = c.shoppingRepo.restore(hid, item)

    fun setListQuantity(item: ShoppingItem, quantity: Int) = c.shoppingRepo.setQuantity(hid, item.id, quantity)

    // --- Ricette ---

    fun setApiKey(key: String?) = c.recipeRepo.setApiKey(hid, key)

    fun loadRecipes() {
        val key = apiKey.value ?: return
        val all = products.value.orEmpty().sortedBy { it.expiryEpochDay }
        val expiring = all.filter { Dates.daysLeft(it.expiryEpochDay) in -2..4 }.ifEmpty { all.take(5) }
        if (expiring.isEmpty()) {
            _recipes.value = RecipeState.Error("Il frigo è vuoto: aggiungi qualche prodotto prima.")
            return
        }
        val others = (all - expiring.toSet()).filter { Dates.daysLeft(it.expiryEpochDay) >= 0 }.take(20)
        _recipes.value = RecipeState.Loading
        viewModelScope.launch {
            _recipes.value = try {
                RecipeState.Done(c.recipeRepo.suggest(key, expiring.take(15), others))
            } catch (e: RecipeException) {
                RecipeState.Error(e.message ?: "Qualcosa è andato storto")
            }
        }
    }

    fun setDailySummary(on: Boolean) {
        viewModelScope.launch { c.settingsRepo.setDailySummary(on) }
    }

    fun setAutoAddToList(on: Boolean) {
        viewModelScope.launch { c.settingsRepo.setAutoAddToList(on) }
    }

    fun updateProduct(p: Product, name: String, date: LocalDate, reminders: Set<Int>, quantity: Int) =
        c.productRepo.update(hid, p.id, name, date.toEpochDay(), reminders, quantity)

    fun setQuantity(p: Product, quantity: Int) = c.productRepo.setQuantity(hid, p.id, quantity)

    fun deleteProduct(p: Product) = c.productRepo.delete(hid, p.id)

    fun restoreProduct(p: Product) = c.productRepo.restore(hid, p)

    fun setDefaultReminders(days: Set<Int>) {
        viewModelScope.launch { c.settingsRepo.setDefaultReminderDays(days) }
    }

    fun renameFridge(name: String) {
        if (name.isNotBlank()) c.householdRepo.renameHousehold(hid, name)
    }

    fun renameMe(name: String) {
        if (name.isBlank()) return
        _userName.value = name.trim()
        c.householdRepo.renameUser(session.uid, hid, name)
        c.authRepo.updateDisplayName(name)
    }

    fun setThemeMode(mode: ThemeMode) {
        viewModelScope.launch { c.settingsRepo.setThemeMode(mode) }
    }

    fun setNotifyTime(hour: Int, minute: Int) {
        viewModelScope.launch { c.settingsRepo.setNotifyTime(hour, minute) }
    }

    fun leaveFridge(onError: (String) -> Unit) {
        viewModelScope.launch {
            try {
                c.householdRepo.leaveHousehold(session.uid, hid)
                ReminderScheduler.cancelAll(app)
            } catch (e: Exception) {
                onError(e.localizedMessage ?: "Operazione non riuscita")
            }
        }
    }

    fun signOut() {
        ReminderScheduler.cancelAll(app)
        c.authRepo.signOut()
    }
}
