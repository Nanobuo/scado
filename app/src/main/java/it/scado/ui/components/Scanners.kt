package it.scado.ui.components

import android.content.Context
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import it.scado.scan.BarcodeLookup
import it.scado.scan.DateReader
import it.scado.ui.FridgeViewModel
import kotlinx.coroutines.launch
import java.io.File
import java.time.LocalDate

/** Le due "fotocamere" del form: codice a barre e data stampata. */
class Scanners(
    val scanBarcode: () -> Unit,
    val scanDate: () -> Unit,
    val busy: Boolean,
)

@Composable
fun rememberScanners(
    vm: FridgeViewModel,
    onBarcode: (code: String, name: String?, date: LocalDate?) -> Unit,
    onDate: (LocalDate) -> Unit,
): Scanners {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var photoPath by rememberSaveable { mutableStateOf<String?>(null) }
    val barcodeCallback by rememberUpdatedState(onBarcode)
    val dateCallback by rememberUpdatedState(onDate)

    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val path = photoPath ?: return@rememberLauncherForActivityResult
        val file = File(path)
        if (!ok) {
            file.delete()
            return@rememberLauncherForActivityResult
        }
        busy = true
        scope.launch {
            val date = DateReader.read(context, Uri.fromFile(file))
            file.delete()
            busy = false
            if (date != null) dateCallback(date)
            else toast(context, "Non riesco a leggere la data: prova più da vicino o sceglila a mano.")
        }
    }

    return Scanners(
        scanBarcode = {
            scope.launch {
                val code = BarcodeLookup.scan(context) ?: return@launch
                busy = true
                val result = vm.lookupBarcode(code)
                busy = false
                if (result.name == null) toast(context, "Prodotto non trovato: scrivi tu il nome, la prossima volta lo ricorderò.")
                barcodeCallback(code, result.name, result.date)
            }
        },
        scanDate = {
            val dir = File(context.cacheDir, "photos").apply { mkdirs() }
            val file = File(dir, "scadenza_${System.currentTimeMillis()}.jpg")
            photoPath = file.absolutePath
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", file)
            try {
                camera.launch(uri)
            } catch (e: Exception) {
                toast(context, "Nessuna app fotocamera disponibile.")
            }
        },
        busy = busy,
    )
}

private fun toast(context: Context, text: String) =
    Toast.makeText(context, text, Toast.LENGTH_LONG).show()
