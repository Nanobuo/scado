package it.scado.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SuggestionChip
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import it.scado.data.Recipe
import it.scado.ui.FridgeViewModel
import it.scado.ui.RecipeState
import it.scado.util.Emoji

/** "Cosa cucino?": tre ricette con quello che sta per scadere. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RecipesScreen(vm: FridgeViewModel, onBack: () -> Unit, onSettings: () -> Unit) {
    val state by vm.recipes.collectAsStateWithLifecycle()
    val key by vm.apiKey.collectAsStateWithLifecycle()

    LaunchedEffect(key) {
        if (key != null && (state is RecipeState.Idle)) vm.loadRecipes()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Cosa cucino?") },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Indietro") }
                },
                actions = {
                    if (key != null && state !is RecipeState.Loading) {
                        IconButton(onClick = vm::loadRecipes) { Icon(Icons.Default.Refresh, "Altre ricette") }
                    }
                },
            )
        },
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            if (key == null) {
                Message(
                    "👩‍🍳",
                    "Serve una chiave API di Claude",
                    "Le ricette le inventa Claude, l'intelligenza artificiale di Anthropic. " +
                        "Crea una chiave su console.anthropic.com e incollala nelle impostazioni: " +
                        "varrà per tutto il frigo.",
                )
                Button(onClick = onSettings, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                    Text("Apri le impostazioni")
                }
                return@Column
            }
            when (val s = state) {
                RecipeState.Idle, RecipeState.Loading -> {
                    Spacer(Modifier.height(48.dp))
                    CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally))
                    Text(
                        "Sto pensando a cosa cucinare con quello che scade…",
                        textAlign = TextAlign.Center,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                is RecipeState.Error -> {
                    Message("🤔", "Niente ricette", s.message)
                    OutlinedButton(onClick = vm::loadRecipes, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                        Text("Riprova")
                    }
                }
                is RecipeState.Done -> {
                    s.recipes.forEach { RecipeCard(it) }
                    TextButton(onClick = vm::loadRecipes, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                        Text("Altre idee")
                    }
                }
            }
        }
    }
}

@Composable
private fun Message(emoji: String, title: String, text: String) {
    Column(
        Modifier.fillMaxWidth().padding(top = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(emoji, fontSize = 56.sp)
        Text(title, style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center)
        Text(text, textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RecipeCard(r: Recipe) {
    var open by rememberSaveable(r.title) { mutableStateOf(false) }
    Card(
        onClick = { open = !open },
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow),
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(r.title, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                r.minutes?.let {
                    Spacer(Modifier.width(8.dp))
                    Text("⏱️ $it'", style = MaterialTheme.typography.labelLarge)
                }
            }
            if (r.uses.isNotEmpty()) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    r.uses.forEach { SuggestionChip(onClick = { open = !open }, label = { Text("${Emoji.forName(it)} $it") }) }
                }
            }
            if (open) {
                HorizontalDivider()
                Text("Ingredienti", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                r.ingredients.forEach { Text("• $it") }
                Text("Preparazione", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                r.steps.forEachIndexed { i, step -> Text("${i + 1}. $step") }
            } else {
                Text(
                    "Tocca per la ricetta",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.primary,
                )
            }
        }
    }
}
