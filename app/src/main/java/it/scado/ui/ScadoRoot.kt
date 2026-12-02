package it.scado.ui

import android.app.Application
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.foundation.background
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import it.scado.AppContainer
import it.scado.ScadoApp
import it.scado.ui.screens.AuthScreen
import it.scado.ui.screens.HomeScreen
import it.scado.ui.screens.HouseholdSetupScreen
import it.scado.ui.screens.RecipesScreen
import it.scado.ui.screens.SettingsScreen
import it.scado.ui.screens.ShoppingListScreen
import it.scado.ui.screens.StatsScreen
import it.scado.ui.screens.ShoppingScreen
import it.scado.update.UpdateDialog
import it.scado.update.UpdateViewModel

@Composable
fun ScadoRoot(openShopping: Boolean, onShoppingOpened: () -> Unit) {
    val app = LocalContext.current.applicationContext as ScadoApp
    val container = app.container
    val sessionVm: SessionViewModel = viewModel(
        factory = viewModelFactory { initializer { SessionViewModel(container) } }
    )
    val state by sessionVm.state.collectAsStateWithLifecycle()
    // Legato all'Activity: controlla gli aggiornamenti all'avvio, su qualsiasi schermata.
    val updateVm: UpdateViewModel = viewModel()

    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        when (val s = state) {
            SessionState.Loading -> CircularProgressIndicator(Modifier.align(Alignment.Center))
            SessionState.SignedOut -> AuthScreen(container.authRepo)
            is SessionState.NoHousehold -> HouseholdSetupScreen(container, s)
            is SessionState.Ready -> key(s.uid, s.householdId) {
                FridgeNav(app, container, s, openShopping, onShoppingOpened) {
                    updateVm.check(manual = true)
                }
            }
        }
    }
    UpdateDialog(updateVm)
}

@Composable
private fun FridgeNav(
    app: Application,
    container: AppContainer,
    session: SessionState.Ready,
    openShopping: Boolean,
    onShoppingOpened: () -> Unit,
    onCheckUpdates: () -> Unit,
) {
    val vm: FridgeViewModel = viewModel(
        key = "fridge_${session.uid}_${session.householdId}",
        factory = viewModelFactory { initializer { FridgeViewModel(app, container, session) } },
    )
    LaunchedEffect(session.userName) { vm.onUserNameChanged(session.userName) }
    val nav = rememberNavController()

    NavHost(nav, startDestination = "home") {
        composable("home") {
            HomeScreen(
                vm = vm,
                onShopping = { nav.navigate("shopping") { launchSingleTop = true } },
                onSettings = { nav.navigate("settings") { launchSingleTop = true } },
                onShoppingList = { nav.navigate("list") { launchSingleTop = true } },
                onRecipes = { nav.navigate("recipes") { launchSingleTop = true } },
                onStats = { nav.navigate("stats") { launchSingleTop = true } },
            )
        }
        composable("list") {
            ShoppingListScreen(
                vm,
                onBack = { nav.popBackStack() },
                onShopping = { nav.navigate("shopping") { launchSingleTop = true } },
            )
        }
        composable("stats") { StatsScreen(vm, onBack = { nav.popBackStack() }) }
        composable("recipes") {
            RecipesScreen(
                vm,
                onBack = { nav.popBackStack() },
                onSettings = { nav.navigate("settings") { launchSingleTop = true } },
            )
        }
        composable("shopping") { ShoppingScreen(vm, onDone = { nav.popBackStack() }) }
        composable("settings") { SettingsScreen(vm, onBack = { nav.popBackStack() }, onCheckUpdates = onCheckUpdates) }
    }

    LaunchedEffect(openShopping) {
        if (openShopping) {
            nav.navigate("shopping") { launchSingleTop = true }
            onShoppingOpened()
        }
    }
}
