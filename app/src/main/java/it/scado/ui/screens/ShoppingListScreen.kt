package it.scado.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.SuggestionChip
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import it.scado.data.MAX_QUANTITY
import it.scado.data.ShoppingItem
import it.scado.data.catalogKey
import it.scado.data.matching
import it.scado.ui.FridgeViewModel
import it.scado.util.Emoji
import kotlinx.coroutines.launch

/** La lista della spesa condivisa: la vedono e la modificano tutti i membri del frigo. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ShoppingListScreen(vm: FridgeViewModel, onBack: () -> Unit, onShopping: () -> Unit) {
    val items by vm.shopping.collectAsStateWithLifecycle()
    val catalog by vm.catalog.collectAsStateWithLifecycle()
    val products by vm.products.collectAsStateWithLifecycle()
    var text by rememberSaveable { mutableStateOf("") }
    val snackbar = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    fun add(name: String = text) {
        if (name.isBlank()) return
        vm.addToList(name)
        text = ""
    }

    fun tick(item: ShoppingItem) {
        vm.removeFromList(item)
        scope.launch {
            snackbar.currentSnackbarData?.dismiss()
            val r = snackbar.showSnackbar("${item.label} preso", actionLabel = "Annulla", duration = SnackbarDuration.Short)
            if (r == SnackbarResult.ActionPerformed) vm.restoreListItem(item)
        }
    }

    // Idee: ciò che compriamo spesso e che ora non è né in frigo né in lista.
    val listed = items.orEmpty().map { catalogKey(it.name) }.toSet()
    val inFridge = products.orEmpty().map { catalogKey(it.name) }.toSet()
    val ideas = if (text.isBlank()) {
        catalog.filter { it.count >= 2 && it.key !in listed && it.key !in inFridge }.take(8)
    } else {
        catalog.matching(text, 6).filter { it.key !in listed }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Lista della spesa") },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Indietro") }
                },
            )
        },
        floatingActionButton = {
            if (!items.isNullOrEmpty()) {
                ExtendedFloatingActionButton(
                    onClick = onShopping,
                    icon = { Icon(Icons.Default.ShoppingCart, null) },
                    text = { Text("Ho fatto la spesa") },
                    modifier = Modifier.padding(bottom = 72.dp),
                )
            }
        },
        snackbarHost = { SnackbarHost(snackbar) },
        bottomBar = {
            Surface(tonalElevation = 3.dp) {
                Column(
                    Modifier.fillMaxWidth().navigationBarsPadding().imePadding().padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (ideas.isNotEmpty()) {
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            ideas.forEach { idea ->
                                SuggestionChip(
                                    onClick = { add(idea.name) },
                                    label = { Text("${Emoji.forName(idea.name)} ${idea.name}") },
                                )
                            }
                        }
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        OutlinedTextField(
                            value = text,
                            onValueChange = { text = it },
                            placeholder = { Text("Cosa manca?") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(
                                capitalization = KeyboardCapitalization.Sentences,
                                imeAction = ImeAction.Done,
                            ),
                            keyboardActions = KeyboardActions(onDone = { add() }),
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(8.dp))
                        FilledIconButton(onClick = { add() }, enabled = text.isNotBlank()) {
                            Icon(Icons.Default.Add, "Aggiungi")
                        }
                    }
                }
            }
        },
    ) { padding ->
        val list = items
        when {
            list == null -> Box(Modifier.fillMaxSize().padding(padding), Alignment.Center) {
                CircularProgressIndicator()
            }
            list.isEmpty() -> Column(
                Modifier.fillMaxSize().padding(padding).padding(32.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text("📝", fontSize = 56.sp)
                Spacer(Modifier.height(12.dp))
                Text("La lista è vuota", style = MaterialTheme.typography.titleLarge)
                Spacer(Modifier.height(6.dp))
                Text(
                    "Scrivi qui sotto cosa manca: lo vedranno tutti quelli del frigo. " +
                        "Quando finisci un prodotto lo aggiungo io.",
                    textAlign = TextAlign.Center,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            else -> LazyColumn(
                contentPadding = PaddingValues(
                    start = 16.dp, end = 16.dp,
                    top = padding.calculateTopPadding() + 8.dp,
                    bottom = padding.calculateBottomPadding() + 88.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(list, key = { it.id }) { item ->
                    Card(
                        modifier = Modifier.fillMaxWidth().animateItem(),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow),
                    ) {
                        Row(Modifier.padding(start = 4.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Checkbox(checked = false, onCheckedChange = { tick(item) })
                            Text(Emoji.forName(item.name), fontSize = 22.sp)
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f).padding(vertical = 10.dp)) {
                                Text(item.name, style = MaterialTheme.typography.titleMedium)
                                item.addedByName?.let {
                                    Text(
                                        "da $it",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                            IconButton(
                                onClick = { vm.setListQuantity(item, item.quantity - 1) },
                                enabled = item.quantity > 1,
                            ) { Icon(Icons.Default.Remove, "Uno in meno") }
                            Text("${item.quantity}", style = MaterialTheme.typography.titleMedium)
                            IconButton(
                                onClick = { vm.setListQuantity(item, item.quantity + 1) },
                                enabled = item.quantity < MAX_QUANTITY,
                            ) { Icon(Icons.Default.Add, "Uno in più") }
                        }
                    }
                }
            }
        }
    }
}
