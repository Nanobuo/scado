package it.scado.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import it.scado.data.ConsumptionEvent
import it.scado.data.Outcome
import it.scado.data.catalogKey
import it.scado.ui.FridgeViewModel
import it.scado.util.Dates
import it.scado.util.Emoji
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.TextStyle
import java.util.Locale

/** Mangiato o buttato: quanto stiamo sprecando, mese per mese. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StatsScreen(vm: FridgeViewModel, onBack: () -> Unit) {
    val events by vm.events.collectAsStateWithLifecycle()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Mangiato o buttato") },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Indietro") }
                },
            )
        },
    ) { padding ->
        val list = events
        if (list == null) {
            Box(Modifier.fillMaxSize().padding(padding), Alignment.Center) { CircularProgressIndicator() }
            return@Scaffold
        }
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            if (list.isEmpty()) {
                Column(
                    Modifier.fillMaxWidth().padding(top = 48.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text("📊", fontSize = 56.sp)
                    Spacer(Modifier.height(12.dp))
                    Text("Ancora nessun dato", style = MaterialTheme.typography.titleLarge)
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "Scorri un prodotto verso destra quando lo mangiate e verso sinistra quando lo buttate: " +
                            "qui vedrai quanto riuscite a non sprecare.",
                        textAlign = TextAlign.Center,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                return@Column
            }
            MonthSummary(list)
            MonthsChart(list)
            TopList("Buttati più spesso", list.filter { it.outcome == Outcome.WASTED }, MaterialTheme.colorScheme.error)
            TopList("I più mangiati", list.filter { it.outcome == Outcome.EATEN }, MaterialTheme.colorScheme.primary)
            Text(
                "Dati degli ultimi sei mesi, condivisi da tutto il frigo.",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

private fun YearMonth.contains(epochDay: Long): Boolean {
    val d = LocalDate.ofEpochDay(epochDay)
    return d.year == year && d.monthValue == monthValue
}

private fun List<ConsumptionEvent>.count(outcome: Outcome) = filter { it.outcome == outcome }.sumOf { it.quantity }

@Composable
private fun MonthSummary(events: List<ConsumptionEvent>) {
    val month = YearMonth.from(Dates.today())
    val thisMonth = events.filter { month.contains(it.epochDay) }
    val eaten = thisMonth.count(Outcome.EATEN)
    val wasted = thisMonth.count(Outcome.WASTED)
    val total = eaten + wasted
    val saved = if (total > 0) eaten.toFloat() / total else 0f
    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer)) {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(
                month.month.getDisplayName(TextStyle.FULL_STANDALONE, Locale.ITALIAN)
                    .replaceFirstChar { it.titlecase(Locale.ITALIAN) },
                style = MaterialTheme.typography.titleMedium,
            )
            if (total == 0) {
                Text("Questo mese ancora niente: si comincia!", style = MaterialTheme.typography.bodyLarge)
                return@Column
            }
            Text(
                "${(saved * 100).toInt()}% salvato",
                style = MaterialTheme.typography.displaySmall,
                fontWeight = FontWeight.Bold,
            )
            LinearProgressIndicator(
                progress = { saved },
                modifier = Modifier.fillMaxWidth().height(10.dp).clip(CircleShape),
                color = MaterialTheme.colorScheme.primary,
                trackColor = MaterialTheme.colorScheme.error.copy(alpha = 0.6f),
                drawStopIndicator = {},
            )
            Text("🍽️ $eaten mangiati · 🗑️ $wasted buttati", style = MaterialTheme.typography.bodyLarge)
            Text(
                when {
                    saved >= 0.9f -> "Bravissimi, quasi zero sprechi! 🌱"
                    saved >= 0.7f -> "Ottimo lavoro, continuate così."
                    saved >= 0.5f -> "Si può fare di meglio: date un'occhiata a ciò che scade prima di cucinare."
                    else -> "Tanti sprechi questo mese: prova ad attivare il riepilogo quotidiano."
                },
                style = MaterialTheme.typography.bodyMedium,
            )
        }
    }
}

@Composable
private fun MonthsChart(events: List<ConsumptionEvent>) {
    val current = YearMonth.from(Dates.today())
    val months = (5 downTo 0).map { current.minusMonths(it.toLong()) }
    val data = months.map { m ->
        val inMonth = events.filter { m.contains(it.epochDay) }
        Triple(m, inMonth.count(Outcome.EATEN), inMonth.count(Outcome.WASTED))
    }
    val max = data.maxOf { it.second + it.third }.coerceAtLeast(1)
    val eatenColor = MaterialTheme.colorScheme.primary
    val wastedColor = MaterialTheme.colorScheme.error

    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Ultimi sei mesi", style = MaterialTheme.typography.titleMedium)
            Row(
                Modifier.fillMaxWidth().height(140.dp),
                horizontalArrangement = Arrangement.SpaceEvenly,
                verticalAlignment = Alignment.Bottom,
            ) {
                data.forEach { (_, eaten, wasted) ->
                    Column(
                        Modifier.width(28.dp).fillMaxHeight(),
                        verticalArrangement = Arrangement.Bottom,
                    ) {
                        if (wasted > 0) {
                            Box(
                                Modifier.fillMaxWidth().weight(wasted.toFloat() / max, fill = true)
                                    .clip(RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp))
                                    .background(wastedColor)
                            )
                        }
                        if (eaten > 0) {
                            Box(
                                Modifier.fillMaxWidth().weight(eaten.toFloat() / max, fill = true)
                                    .clip(if (wasted > 0) RoundedCornerShape(0.dp) else RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp))
                                    .background(eatenColor)
                            )
                        }
                        val empty = 1f - (eaten + wasted).toFloat() / max
                        if (empty > 0f) Spacer(Modifier.weight(empty))
                    }
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                data.forEach { (m, _, _) ->
                    Text(
                        m.month.getDisplayName(TextStyle.SHORT, Locale.ITALIAN),
                        style = MaterialTheme.typography.labelSmall,
                        modifier = Modifier.width(36.dp),
                        textAlign = TextAlign.Center,
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Legend(eatenColor, "Mangiati")
                Legend(wastedColor, "Buttati")
            }
        }
    }
}

@Composable
private fun Legend(color: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(color))
        Spacer(Modifier.width(6.dp))
        Text(label, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
private fun TopList(title: String, events: List<ConsumptionEvent>, color: Color) {
    if (events.isEmpty()) return
    val top = events.groupBy { catalogKey(it.name) }
        .map { (_, list) -> list.first().name to list.sumOf { it.quantity } }
        .sortedByDescending { it.second }
        .take(5)
    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            top.forEach { (name, n) ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(Emoji.forName(name), fontSize = 20.sp)
                    Spacer(Modifier.width(10.dp))
                    Text(name, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                    Text("×$n", color = color, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}
