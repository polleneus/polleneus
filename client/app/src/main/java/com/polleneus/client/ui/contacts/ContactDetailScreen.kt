package com.polleneus.client.ui.contacts

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.polleneus.client.mesh.MeshController
import com.polleneus.client.mesh.TrustState
import com.polleneus.client.ui.components.BadgeKind
import com.polleneus.client.ui.components.Faceplate
import com.polleneus.client.ui.components.HDivider
import com.polleneus.client.ui.components.HoldToConfirm
import com.polleneus.client.ui.components.TFoot
import com.polleneus.client.ui.components.TLabel
import com.polleneus.client.ui.components.TrustBadge
import com.polleneus.client.ui.theme.MartianMono
import com.polleneus.client.ui.theme.Pn
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * Contact detail (design system §5) — reached by tapping a contacts row; the row chevron now
 * leads here (was a dead affordance). The only surface that reaches `setAlias` (rename, local-only)
 * and `forget` (destructive hold). No presence/online state — none exists.
 */
@Composable
fun ContactDetailScreen(controller: MeshController, contactId: String, onBack: () -> Unit) {
    val contacts by controller.contacts.collectAsState()
    val c = contacts.find { it.id == contactId }

    // If the contact vanishes (just forgotten, or a panic wipe), fall back to the list.
    LaunchedEffect(c == null) { if (c == null) onBack() }
    if (c == null) return

    val fmt = remember { DateTimeFormatter.ofPattern("MM-dd").withZone(ZoneId.systemDefault()) }
    var alias by remember(contactId) { mutableStateOf(c.alias ?: "") }

    Column(
        Modifier.fillMaxSize().padding(horizontal = 16.dp).verticalScroll(rememberScrollState()),
    ) {
        // ---- header: back + title ----
        Row(
            Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            BasicText(
                "‹ contacts",
                modifier = Modifier
                    .clickable(role = Role.Button, onClick = onBack)
                    .padding(vertical = 4.dp, horizontal = 2.dp),
                style = TextStyle(
                    fontFamily = MartianMono, fontSize = 12.sp, fontWeight = FontWeight.W500,
                    letterSpacing = 0.06.em, color = Pn.Accent,
                ),
            )
            Spacer(Modifier.weight(1f))
            when {
                c.state == TrustState.PENDING -> TrustBadge(BadgeKind.PENDING)
                c.pq -> TrustBadge(BadgeKind.PQ)
                else -> TrustBadge(BadgeKind.CLASSICAL)
            }
        }

        // ---- identity faceplate ----
        Faceplate {
            Column(Modifier.padding(16.dp)) {
                BasicText(
                    (c.alias ?: c.keyChunk).uppercase(),
                    style = TextStyle(
                        fontFamily = MartianMono, fontSize = 16.sp, fontWeight = FontWeight.W700,
                        letterSpacing = 0.08.em, color = if (c.alias != null) Pn.Ink else Pn.InkFaint,
                    ),
                )
                Spacer(Modifier.height(10.dp))
                TLabel("Key")
                Spacer(Modifier.height(4.dp))
                BasicText(
                    c.keyChunk,
                    style = TextStyle(
                        fontFamily = MartianMono, fontSize = 14.5.sp, fontWeight = FontWeight.W500,
                        letterSpacing = 0.05.em, color = Pn.Ink,
                    ),
                )
                Spacer(Modifier.height(10.dp))
                if (c.state == TrustState.VERIFIED) {
                    TFoot("you compared codes in person on ${c.verifiedAt?.let { fmt.format(it) } ?: "—"}")
                } else {
                    TFoot("compare codes in person to finish — cannot be sent to", color = Pn.Accent)
                }
            }
        }

        Spacer(Modifier.height(20.dp))

        // ---- rename (local-only) ----
        TLabel("Alias — this phone only")
        Spacer(Modifier.height(8.dp))
        Box(
            Modifier.fillMaxWidth().border(1.dp, Pn.Line).padding(horizontal = 12.dp, vertical = 12.dp),
        ) {
            if (alias.isEmpty()) {
                BasicText(
                    "name this contact…",
                    style = TextStyle(fontFamily = MartianMono, fontSize = 13.sp, color = Pn.InkGhost),
                )
            }
            BasicTextField(
                value = alias,
                onValueChange = { alias = it },
                singleLine = true,
                textStyle = TextStyle(fontFamily = MartianMono, fontSize = 13.sp, color = Pn.Ink),
                cursorBrush = SolidColor(Pn.Accent),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            TFoot("an alias never travels with a message")
            Spacer(Modifier.weight(1f))
            val dirty = alias.trim() != (c.alias ?: "")
            BasicText(
                "SAVE",
                modifier = Modifier
                    .clickable(enabled = dirty, role = Role.Button) {
                        controller.setAlias(contactId, alias.trim())
                    }
                    .border(1.dp, if (dirty) Pn.Accent.copy(alpha = 0.5f) else Pn.Line)
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                style = TextStyle(
                    fontFamily = MartianMono, fontSize = 9.sp, fontWeight = FontWeight.W500,
                    letterSpacing = 0.16.em, color = if (dirty) Pn.Accent else Pn.InkGhost,
                ),
            )
        }

        Spacer(Modifier.height(28.dp))
        HDivider()
        Spacer(Modifier.height(20.dp))

        // ---- forget (destructive: hold, never a tap) ----
        HoldToConfirm(
            text = "forget this contact",
            sub = "hold — removes this phone's record",
            onComplete = {
                controller.forget(contactId)
                onBack()
            },
        )
        Spacer(Modifier.height(10.dp))
        TFoot(
            "copies other phones already carry fade on their own timers — forgetting is this device only",
            Modifier.align(Alignment.CenterHorizontally),
            color = Pn.InkGhost,
        )
        Spacer(Modifier.height(24.dp))
    }
}
