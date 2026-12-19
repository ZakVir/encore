package app.encore.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.viewmodel.compose.viewModel
import app.encore.android.model.EncoreStore
import app.encore.android.ui.EncoreApp
import app.encore.android.ui.common.EncoreColors

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(primary = EncoreColors.Pink, background = Color.Black, surface = Color.Black)) {
                val store: EncoreStore = viewModel()
                EncoreApp(store)
            }
        }
    }
}
