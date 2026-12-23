/* The currency picker, for the calculator and for Today's second currency. */
package com.bluelytics.mobileapp.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import com.bluelytics.mobileapp.ui.theme.Text
import androidx.compose.material3.SheetValue
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.bluelytics.mobileapp.domain.CalcCurrency
import com.bluelytics.mobileapp.domain.CurrencyGroup
import com.bluelytics.mobileapp.domain.currencyFlag
import com.bluelytics.mobileapp.domain.matchesCurrency
import com.bluelytics.mobileapp.i18n.Strings
import com.bluelytics.mobileapp.ui.theme.Bl
import com.bluelytics.mobileapp.ui.theme.BlType
import com.bluelytics.mobileapp.ui.theme.mono
import com.bluelytics.mobileapp.ui.theme.sans
import com.bluelytics.mobileapp.ui.widgets.Glyph
import com.bluelytics.mobileapp.ui.widgets.GlyphIcon
import com.bluelytics.mobileapp.ui.widgets.edges
import com.bluelytics.mobileapp.ui.widgets.pressable
import kotlinx.coroutines.launch

/** The search field, for tests. */
const val CURRENCY_SEARCH_TAG = "currency-search"

/** The currency picker: search on top, then the main currencies, the Americas, and the rest. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CurrencySheet(currencies: List<CalcCurrency>, selected: String, strings: Strings, onClose: () -> Unit, onPick: (String) -> Unit) {
    // Straight to full height: no half-open stop.
    val sheet = rememberBottomSheetState(initialValue = SheetValue.Hidden, enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded))
    val scope = rememberCoroutineScope()
    val search = rememberTextFieldState()
    val query = search.text.toString()
    fun dismiss(then: () -> Unit) {
        scope.launch { sheet.hide() }.invokeOnCompletion { then() }
    }
    ModalBottomSheet(
        onDismissRequest = onClose,
        sheetState = sheet,
        containerColor = Bl.surface,
        contentColor = Bl.text,
        scrimColor = Bl.ink.copy(alpha = 0.7f),
        shape = RoundedCornerShape(topStart = Bl.radius, topEnd = Bl.radius),
        dragHandle = null,
    ) {
        val matches = currencies.filter { matchesCurrency(it, query) }
        Column(Modifier.fillMaxHeight(0.88f).imePadding()) {
            Row(Modifier.padding(start = Bl.gutter, top = 18.dp, end = 6.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(strings.chooseCurrency, Modifier.weight(1f).semantics { heading() }, style = BlType.h2())
                Box(Modifier.pressable({ dismiss(onClose) }, label = strings.close).padding(11.dp), contentAlignment = Alignment.Center) {
                    GlyphIcon(Glyph.close, 20.dp, Bl.soft)
                }
            }
            Row(
                Modifier
                    .padding(horizontal = Bl.gutter)
                    .fillMaxWidth()
                    .background(Bl.ink.copy(alpha = 0.6f), RoundedCornerShape(2.dp))
                    .border(1.dp, Bl.lineStrong, RoundedCornerShape(2.dp))
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                GlyphIcon(Glyph.search, 18.dp, Bl.dim)
                Spacer(Modifier.width(10.dp))
                val style = sans(16f, height = 1.3f)
                BasicTextField(
                    state = search,
                    modifier = Modifier.weight(1f).padding(vertical = 14.dp).semantics { contentDescription = strings.searchCurrency }.testTag(CURRENCY_SEARCH_TAG),
                    textStyle = style,
                    lineLimits = TextFieldLineLimits.SingleLine,
                    cursorBrush = SolidColor(Bl.brandInk),
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search, autoCorrectEnabled = false, capitalization = KeyboardCapitalization.None),
                    decorator = { inner ->
                        Box {
                            if (query.isEmpty()) Text(strings.searchCurrency, style = style.copy(color = Bl.dim), maxLines = 1)
                            inner()
                        }
                    },
                )
            }
            Spacer(Modifier.height(6.dp))
            if (matches.isEmpty()) {
                Text(strings.noMatches, Modifier.padding(Bl.gutter), style = BlType.body(color = Bl.dim))
            } else {
                LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(bottom = 24.dp)) {
                    var group: CurrencyGroup? = null
                    for (currency in matches) {
                        if (currency.group != group) {
                            group = currency.group
                            val title = when (currency.group) {
                                CurrencyGroup.main -> strings.groupMain
                                CurrencyGroup.americas -> strings.groupAmericas
                                CurrencyGroup.other -> strings.groupOther
                            }
                            item(key = "group-${currency.group}") {
                                Text(
                                    title.uppercase(),
                                    Modifier.padding(start = Bl.gutter, top = 18.dp, end = Bl.gutter, bottom = 8.dp).semantics { heading() },
                                    style = BlType.label(color = Bl.brandInk),
                                )
                            }
                        }
                        item(key = currency.code) {
                            val active = currency.code == selected
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .pressable({ dismiss { onPick(currency.code) } }, label = "${currency.name} (${currency.code})", selected = active, minHeight = 48.dp)
                                    .background(if (active) Bl.brand.copy(alpha = 0.16f) else androidx.compose.ui.graphics.Color.Transparent)
                                    .edges(Bl.line, bottom = 1.dp)
                                    .padding(horizontal = Bl.gutter, vertical = 13.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                // The flag, or an empty slot of the same width so the codes stay aligned.
                                Text(
                                    currencyFlag(currency.code) ?: "",
                                    Modifier.width(32.dp).clearAndSetSemantics {},
                                    style = sans(18f),
                                )
                                Text(
                                    currency.code,
                                    Modifier.width(52.dp),
                                    style = mono(13f, weight = 600, color = if (active) Bl.text else Bl.brandInk, tracking = 0.04f, height = 1.2f),
                                )
                                Text(
                                    currency.name,
                                    Modifier.weight(1f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    style = sans(15.5f, weight = if (active) 600 else 400, color = if (active) Bl.text else Bl.soft, height = 1.25f),
                                )
                                if (active) GlyphIcon(Glyph.check, 18.dp, Bl.up)
                            }
                        }
                    }
                }
            }
        }
    }
}
