package dev.neru.bare

import android.Manifest
import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.animation.ValueAnimator
import android.app.Activity
import android.app.ActivityManager
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Insets
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import android.provider.AlarmClock
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.Editable
import android.text.InputType
import android.text.SpannableStringBuilder
import android.text.TextUtils
import android.text.TextWatcher
import android.text.format.DateFormat
import android.text.style.ForegroundColorSpan
import android.util.Base64
import android.util.TypedValue
import android.view.GestureDetector
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.PixelCopy
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.ViewTreeObserver
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.BaseAdapter
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.GridView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextClock
import android.widget.TextView
import android.window.BackEvent
import android.window.OnBackAnimationCallback
import android.window.OnBackInvokedDispatcher
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.File
import java.net.Inet4Address
import java.net.NetworkInterface
import java.net.URL
import java.util.Collections
import java.util.WeakHashMap
import java.time.LocalDate
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.roundToInt

const val PREFS = "theme"
val THEME: Uri = Uri.parse("content://dev.neru.bare.theme")
private const val STATE = "state"
private const val GRID = 48
const val TERMUX = "com.termux"
const val PLACE = "porto"
private const val FORECAST =
    "https://api.open-meteo.com/v1/forecast?latitude=41.15&longitude=-8.61&timezone=auto&forecast_days=7&forecast_hours=24" +
        "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day" +
        "&hourly=temperature_2m,weather_code,precipitation_probability,is_day" +
        "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
const val GB = 1073741824.0
const val ENTER = 190L
const val EXIT = 120L
const val MORPH = 220L
const val GLIDE = 110L
const val SHIFT = 14
const val RADIUS = 26
const val DESIGN = "design"
const val HEADED = "headed"
private const val STAGGER = 14L
private const val CAP = 8
private const val PICK = 7
val SWATCHES = listOf("red", "green", "yellow", "blue", "magenta", "cyan")
private val COLORS = listOf("bgDim", "bgAlt", "border", "fg", "fgDim", "fgMuted", "accent", "error", "success") + SWATCHES
private val HEX = Regex("#[0-9a-fA-F]{6}")
const val WALLS = "walls"
const val BACKDROP = "backdrop.jpg"
private val ID = Regex("[A-Za-z0-9._+-]+")

fun mix(a: Int, b: Int, t: Float) = Color.rgb(
    (Color.red(a) + (Color.red(b) - Color.red(a)) * t).roundToInt(),
    (Color.green(a) + (Color.green(b) - Color.green(a)) * t).roundToInt(),
    (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t).roundToInt(),
)

class ThemeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val theme = runCatching { JSONObject(intent.getStringExtra("theme") ?: return) }.getOrNull() ?: return
        val clean = JSONObject()
        for (key in COLORS) {
            val value = theme.optString(key)
            if (!HEX.matches(value)) return
            clean.put(key, value)
        }
        theme.optString("bg").takeIf(HEX::matches)?.let { clean.put("bg", it) }
        clean.put("font", theme.optString("font").filter(Char::isLetterOrDigit))
        clean.put("name", theme.optString("name").filter { it.isLetterOrDigit() || it == '-' })
        clean.put("look", if (theme.optString("look") == "solid") "solid" else "flat")
        val image = theme.optString("backdrop").takeIf { it.length < 400_000 }
            ?.let { runCatching { Base64.decode(it, Base64.DEFAULT) }.getOrNull() }
            ?.takeIf { BitmapFactory.decodeByteArray(it, 0, it.size) != null }
        val file = File(context.filesDir, BACKDROP)
        if (image == null) file.delete() else file.writeBytes(image)
        val wall = theme.optString("wall")
        context.getSharedPreferences(WALLS, Context.MODE_PRIVATE).edit().putString("current", if (ID.matches(wall)) wall else "").apply()
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val changed = prefs.getString(PREFS, null) != clean.toString()
        prefs.edit().putString(PREFS, clean.toString()).apply()
        context.contentResolver.notifyChange(THEME, null)
        if (changed) ThemePark.queue(context, clean.getString("name"))
    }
}

object ThemePark {
    private const val PENDING = "themepark"
    private const val PKG = "com.samsung.android.themedesigner"
    private val KINDS = listOf(
        "NotificationPanel" to "overlay_quickstar",
        "Keypad" to "overlay_honeyboard",
        "VolumePanel" to "overlay_volumestar",
    )
    private var armed = false

    fun queue(context: Context, theme: String) {
        val name = theme.filter { it in 'a'..'z' || it in '0'..'9' }
        if (name.isEmpty()) return
        context.getSharedPreferences(PENDING, Context.MODE_PRIVATE).edit().putString(PENDING, name).apply()
        apply(context)
    }

    fun apply(context: Context) {
        val prefs = context.getSharedPreferences(PENDING, Context.MODE_PRIVATE)
        val name = prefs.getString(PENDING, null) ?: return
        val idle = !context.getSystemService(PowerManager::class.java).isInteractive ||
            context.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        if (!idle) return arm(context)
        prefs.edit().remove(PENDING).apply()
        for ((kind, folder) in KINDS) {
            val uri = Uri.parse("themepark://apply/frro/$kind//data/local/tmp/themepark/$folder/saved/$name")
            val intent = Intent("$PKG.ACTION_APPLY", uri)
                .setClassName(PKG, "$PKG.DeepLinkActivity")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            runCatching { context.startActivity(intent) }
        }
    }

    private fun arm(context: Context) {
        if (armed) return
        armed = true
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) = apply(c)
        }
        context.applicationContext.registerReceiver(receiver, IntentFilter(Intent.ACTION_SCREEN_OFF), Context.RECEIVER_NOT_EXPORTED)
    }
}

class ThemeProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor {
        val prefs = requireContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val theme = runCatching { JSONObject(prefs.getString(PREFS, null) ?: "{}") }.getOrDefault(JSONObject())
        return MatrixCursor(arrayOf(PREFS)).apply { addRow(arrayOf(theme.put(DESIGN, prefs.getString(DESIGN, "oneui")).toString())) }
    }

    override fun getType(uri: Uri) = "vnd.android.cursor.item/vnd.dev.neru.bare.theme"

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
}

class WallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val dir = File(context.filesDir, WALLS).apply { mkdirs() }
        val walls = context.getSharedPreferences(WALLS, Context.MODE_PRIVATE)
        val thumbs = intent.extras?.keySet().orEmpty().filter { it.startsWith("t:") && ID.matches(it.removePrefix("t:")) }
        val list = intent.getStringExtra("list")
        when {
            thumbs.isNotEmpty() -> {
                for (key in thumbs) {
                    val data = intent.getStringExtra(key)?.takeIf { it.length < 400_000 } ?: continue
                    val bytes = runCatching { Base64.decode(data, Base64.DEFAULT) }.getOrNull() ?: continue
                    File(dir, key.removePrefix("t:")).writeBytes(bytes)
                }
                walls.edit().putLong("at", System.currentTimeMillis()).apply()
            }
            list != null -> {
                val ids = list.lines().filter(ID::matches)
                dir.listFiles()?.filter { it.name !in ids }?.forEach { it.delete() }
                val current = intent.getStringExtra("current").orEmpty()
                walls.edit()
                    .putString("list", JSONArray(ids).toString())
                    .putString("current", if (ID.matches(current)) current else "")
                    .putString("status", "")
                    .apply()
            }
            else -> walls.edit().putString("status", intent.getStringExtra("status").orEmpty().filter { it.isLetter() || it == ' ' }).apply()
        }
    }
}

class Frost(private val home: Home) : GradientDrawable() {
    private val at = IntArray(2)
    private val drawn = IntArray(2)
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private var framed = false

    fun follow() {
        val view = callback as? View ?: return
        if (!framed || !view.isAttachedToWindow) return
        view.getLocationOnScreen(at)
        if (!at.contentEquals(drawn)) invalidateSelf()
    }

    override fun draw(canvas: Canvas) {
        val view = callback as? View
        val image = home.backdrop
        framed = view != null && image != null && !nested(view)
        if (framed) {
            view!!.getLocationOnScreen(drawn)
            val screen = home.windowManager.currentWindowMetrics.bounds
            canvas.save()
            canvas.clipRect(bounds)
            canvas.translate(bounds.left - drawn[0].toFloat(), bounds.top - drawn[1].toFloat())
            canvas.scale(screen.width() / image!!.width.toFloat(), screen.height() / image.height.toFloat())
            canvas.drawBitmap(image, 0f, 0f, paint)
            canvas.restore()
        }
        super.draw(canvas)
    }

    private fun nested(view: View): Boolean {
        var parent = view.parent
        while (parent is View) {
            if (parent.background is Frost) return true
            parent = parent.parent
        }
        return false
    }
}

class Screen(val key: String, val view: View, val update: () -> Unit = {}, val swipe: ((Int) -> Unit)? = null, val beat: () -> Unit = {})

class Home : Activity(), SharedPreferences.OnSharedPreferenceChangeListener {
    private class App(val label: String, val component: ComponentName, val pixels: Bitmap) {
        val id: String = component.flattenToString()
    }

    class Stats(val memory: Long, val memoryTotal: Long, val disk: Long, val diskTotal: Long, val battery: Int, val charging: Boolean)

    companion object {
        private var apps = listOf<App>()
    }

    private lateinit var prefs: SharedPreferences
    private lateinit var state: SharedPreferences
    lateinit var walls: SharedPreferences
    private lateinit var gestures: GestureDetector
    private lateinit var root: FrameLayout
    private lateinit var home: LinearLayout
    private lateinit var pager: Pages
    private lateinit var beads: LinearLayout
    private lateinit var cards: List<Widget>
    private val boards = mutableListOf<Board>()
    private val decks = mutableListOf<ScrollView>()
    private val shelves = mutableListOf<FrameLayout>()
    private val board: Board get() = boards[pager.page]
    private var turning = false
    private lateinit var edits: LinearLayout
    private var carrying = false
    private lateinit var sheet: FrameLayout
    private lateinit var options: LinearLayout
    private lateinit var drawer: LinearLayout
    private lateinit var grid: GridView
    private lateinit var query: EditText
    private lateinit var sky: ImageView
    private lateinit var degrees: TextView
    private lateinit var spread: TextView
    private lateinit var power: ImageView
    private lateinit var meters: List<Pair<FrameLayout, TextView>>
    private lateinit var agenda: LinearLayout
    private lateinit var cover: ImageView
    private lateinit var track: TextView
    private lateinit var artist: TextView
    private lateinit var toggle: ImageView
    private lateinit var keys: List<ImageView>
    private lateinit var progress: FrameLayout
    private lateinit var link: View
    private lateinit var screen: ImageView
    private lateinit var way: TextView
    private lateinit var scheme: TextView
    private lateinit var chips: LinearLayout
    private lateinit var beam: Beam
    private lateinit var well: FrameLayout
    private lateinit var ripple: Ripple
    private lateinit var gate: TextView
    private lateinit var flow: FrameLayout
    private lateinit var card: LinearLayout
    private lateinit var cardTitle: TextView
    private lateinit var heroRow: LinearLayout
    private lateinit var heroNum: TextView
    private lateinit var heroUnit: TextView
    private var inking: ValueAnimator? = null
    private lateinit var sweep: Sweep
    private var portalPhase = ""
    private var grabbing = false
    val stack = mutableListOf<Screen>()
    private var bars = Insets.NONE
    var controller: MediaController? = null
        private set
    var day: LocalDate = LocalDate.now()
    var shift = 0
    var tab = 0
    var fetching = false
        private set
    lateinit var due: LinearLayout
    var syncing = false
        private set
    private var dueTried = 0L
    private var switching: String? = null
    private var switchedAt = 0L
    private val thumbs = HashMap<String, Pair<Long, Bitmap?>>()
    private val fonts = HashMap<String, Typeface>()
    private val shelved = SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
        stack.lastOrNull()?.takeIf { it.key == "appearance" }?.update?.invoke()
    }
    private val handler = Handler(Looper.getMainLooper())
    val ease = TimeInterpolator { 1f - (1f - it).pow(5) }
    private var shown = listOf<App>()
    private var colors = mapOf<String, Int>()
    var name = ""
        private set
    private var solid = false
    var backdrop: Bitmap? = null
        private set
    private val frosts: MutableSet<Frost> = Collections.newSetFromMap(WeakHashMap())
    var face: Typeface = Typeface.MONOSPACE
        private set
    var oneui = true
        private set
    val heavy: Typeface get() = if (oneui) Typeface.create(Typeface.DEFAULT, 600, false) else face
    private val symbols by lazy { Typeface.createFromAsset(assets, "icons.ttf") }

    private val minute = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, 60_000)
        }
    }

    private val second = object : Runnable {
        override fun run() {
            beat()
            if (playing()) handler.postDelayed(this, 1000)
        }
    }

    private val cells = object : BaseAdapter() {
        override fun getCount() = shown.size

        override fun getItem(i: Int) = shown[i]

        override fun getItemId(i: Int) = i.toLong()

        override fun getView(i: Int, old: View?, parent: ViewGroup): View {
            val cell = old as? LinearLayout ?: LinearLayout(this@Home).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
                stateListAnimator = bounce(0.9f)
                addView(icon(if (oneui) 54 else 44))
                addView(
                    text(if (oneui) 12f else 11f, if (oneui) "fg" else "fgDim").apply {
                        gravity = Gravity.CENTER
                        maxLines = if (oneui) 1 else 2
                        ellipsize = TextUtils.TruncateAt.END
                        setPadding(0, dp(6), 0, 0)
                    },
                )
            }
            draw(cell.getChildAt(0) as ImageView, shown[i])
            (cell.getChildAt(1) as TextView).text = shown[i].label
            return cell
        }
    }

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        state = getSharedPreferences(STATE, MODE_PRIVATE)
        walls = getSharedPreferences(WALLS, MODE_PRIVATE)
        ThemePark.apply(this)
        gestures = GestureDetector(
            this,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onFling(from: MotionEvent?, to: MotionEvent, velocityX: Float, velocityY: Float): Boolean {
                    if (from == null || carrying || board.editing || sheet.visibility == View.VISIBLE) return false
                    val dx = to.x - from.x
                    val dy = to.y - from.y
                    val top = stack.lastOrNull()
                    if (top != null) {
                        val swipe = top.swipe ?: return false
                        if (abs(dx) < dp(80) || abs(velocityX) < abs(velocityY)) return false
                        swipe(if (dx < 0) 1 else -1)
                        return true
                    }
                    if (abs(dy) < dp(80) || abs(velocityY) < abs(velocityX)) return false
                    val open = drawer.visibility == View.VISIBLE
                    val deck = decks[pager.page]
                    val at = IntArray(2).also(deck::getLocationOnScreen)
                    if (!open && from.rawY < at[1] + deck.height && deck.canScrollVertically(if (dy < 0) 1 else -1)) return false
                    when {
                        dy < 0 && !open -> open()
                        dy > 0 && open && !grid.canScrollVertically(-1) -> close()
                        dy > 0 && !open -> shade()
                        else -> return false
                    }
                    return true
                }
            },
        )
        window.setDecorFitsSystemWindows(false)
        onBackInvokedDispatcher.registerOnBackInvokedCallback(
            OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            object : OnBackAnimationCallback {
                override fun onBackProgressed(event: BackEvent) = lean(event.progress)

                override fun onBackCancelled() = lean(0f, true)

                override fun onBackInvoked() = back()
            },
        )
        prefs.registerOnSharedPreferenceChangeListener(this)
        walls.registerOnSharedPreferenceChangeListener(shelved)
        beam = Beam(this, runCatching { JSONObject(assets.open("localsend.json").bufferedReader().use { it.readText() }) }.getOrDefault(JSONObject()))
        beam.changed = ::portalTile
        Inbox.start(this)
        window.decorView.viewTreeObserver.addOnPreDrawListener {
            frosts.forEach(Frost::follow)
            true
        }
        build()
        if (saved == null) shared(intent)
    }

    override fun onStart() {
        super.onStart()
        Listener.changed = ::live
        handler.post(minute)
        reload()
        serve()
        beam.listen()
        if (stack.isEmpty()) rise(home, -1)
    }

    private fun reload() {
        Thread {
            val found = load()
            runOnUiThread {
                apps = found
                filter()
                pin()
                refresh()
            }
        }.start()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val turn = when (event.keyCode) {
            KeyEvent.KEYCODE_VOLUME_UP -> "forward"
            KeyEvent.KEYCODE_VOLUME_DOWN -> "back"
            else -> null
        }
        if (turn == null || stack.lastOrNull()?.key != "remote") return super.dispatchKeyEvent(event)
        if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) remote(turn)
        return true
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        gestures.onTouchEvent(event)
        return super.dispatchTouchEvent(event)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        refresh()
        if (code == 1 && results.firstOrNull() == PackageManager.PERMISSION_GRANTED) go("agenda")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        land()
        shared(intent)
    }

    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        super.onActivityResult(code, result, data)
        if (code != PICK || result != RESULT_OK || data == null) return
        val clip = data.clipData
        offer(if (clip != null) List(clip.itemCount) { clip.getItemAt(it).uri } else listOfNotNull(data.data), "")
    }

    override fun onStop() {
        super.onStop()
        Listener.changed = null
        handler.removeCallbacks(minute)
        handler.removeCallbacks(second)
        beam.quiet()
        close(false)
        hide(false)
    }

    override fun onDestroy() {
        super.onDestroy()
        prefs.unregisterOnSharedPreferenceChangeListener(this)
        walls.unregisterOnSharedPreferenceChangeListener(shelved)
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences?, key: String?) {
        build()
        reload()
    }

    fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    fun sp(value: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, value, resources.displayMetrics)

    fun color(key: String) = colors.getValue(key)

    fun fill(key: String, alpha: Int) = color(key) and 0xffffff or (alpha shl 24)

    fun font(family: String): Typeface =
        fonts.getOrPut(family) { runCatching { Typeface.createFromAsset(assets, "fonts/$family.ttf") }.getOrDefault(Typeface.MONOSPACE) }

    fun text(size: Float, key: String, value: CharSequence = "") = TextView(this).apply {
        textSize = size
        typeface = face
        setTextColor(color(key))
        text = value
    }

    fun line(size: Float, key: String, value: CharSequence = "") = text(size, key, value).apply {
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }

    private fun clock(format: String, size: Float, key: String) = TextClock(this).apply {
        format12Hour = format
        format24Hour = format
        textSize = size
        typeface = face
        setTextColor(color(key))
    }

    fun span(vararg parts: Pair<String, String>): CharSequence {
        val out = SpannableStringBuilder()
        for ((value, key) in parts) out.append(value, ForegroundColorSpan(color(key)), 0)
        return out
    }

    fun say(value: String) = if (oneui) value else value.lowercase()

    fun cap(value: CharSequence): CharSequence = if (oneui && value.isNotEmpty()) value[0].titlecase() + value.substring(1) else value

    fun frost(tint: Int) = Frost(this).apply {
        setColor(tint)
        frosts += this
    }

    fun frame() = if (oneui) {
        lift(frost(color("card")), color("card")).apply { cornerRadius = dp(RADIUS).toFloat() }
    } else {
        frost(veil(0xe0)).apply { setStroke(dp(1), color("border")) }
    }

    fun round(key: String, radius: Int = 999) = GradientDrawable().apply {
        setColor(color(key))
        if (oneui) cornerRadius = dp(radius).toFloat()
    }

    fun dot(key: String) = GradientDrawable().apply {
        setColor(color(key))
        if (oneui) shape = GradientDrawable.OVAL
    }

    fun tint(view: View, key: String) {
        val drawn = view.background as? GradientDrawable
        if (drawn == null) view.setBackgroundColor(color(key)) else drawn.setColor(color(key))
    }

    private fun hair() = maxOf(1, dp(1) / 2)

    private fun rim() = if (Color.luminance(color("card")) < 0.5f) Color.argb(0x14, 255, 255, 255) else Color.argb(0x14, 0, 0, 0)

    fun lift(drawn: GradientDrawable, base: Int) = drawn.apply {
        orientation = GradientDrawable.Orientation.TOP_BOTTOM
        colors = intArrayOf(mix(base, Color.WHITE, if (Color.luminance(base) < 0.5f) 0.03f else 0.5f), base)
        setStroke(hair(), rim())
    }

    fun edge(drawn: GradientDrawable, key: String?) =
        if (oneui) {
            if (key == null) drawn.setStroke(hair(), rim()) else drawn.setStroke(dp(2), color(key))
        } else {
            drawn.setStroke(dp(1), color(key ?: "border"))
        }

    fun tile(vararg children: View) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = frame()
        if (oneui) setPadding(dp(18), dp(13), dp(18), dp(13)) else setPadding(dp(14), dp(12), dp(14), dp(12))
        children.forEach(::addView)
    }

    fun group(vararg children: View) = tile(*children).apply {
        setPadding(dp(if (oneui) 18 else 14), dp(2), dp(if (oneui) 18 else 14), dp(2))
        if (oneui) {
            dividerDrawable = GradientDrawable().apply {
                setColor(fill("border", 0x66))
                setSize(0, maxOf(1, dp(1) / 2))
            }
            showDividers = LinearLayout.SHOW_DIVIDER_MIDDLE
        }
    }

    private fun quick(badge: View, title: View, detail: View) =
        tile(strip(badge, column(title, detail).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = if (badge.visibility == View.GONE) 0 else dp(12) } }))

    fun row(vararg children: Pair<View, Float>) = LinearLayout(this).apply {
        val gap = dp(8)
        isBaselineAligned = false
        setPadding(0, 0, 0, gap)
        children.forEachIndexed { i, (child, weight) ->
            addView(child, LinearLayout.LayoutParams(0, MATCH_PARENT, weight).apply { marginStart = if (i == 0) 0 else gap })
        }
    }

    fun strip(vararg children: View) = LinearLayout(this).apply {
        gravity = Gravity.CENTER_VERTICAL
        children.forEach(::addView)
    }

    fun column(vararg children: View) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        children.forEach(::addView)
    }

    fun space() = View(this).apply { layoutParams = LinearLayout.LayoutParams(0, 0, 1f) }

    fun scroll(content: View) = ScrollView(this).apply {
        isVerticalScrollBarEnabled = false
        addView(content)
    }

    private fun View.params() =
        layoutParams as? LinearLayout.LayoutParams ?: LinearLayout.LayoutParams(layoutParams ?: ViewGroup.LayoutParams(WRAP_CONTENT, WRAP_CONTENT))

    fun <T : View> T.after(space: Int): T = apply { layoutParams = params().apply { marginStart = dp(space) } }

    fun <T : View> T.below(space: Int): T = apply { layoutParams = params().apply { topMargin = dp(space) } }

    fun FrameLayout.put(view: View, where: Int = Gravity.CENTER) =
        addView(view, FrameLayout.LayoutParams(view.layoutParams ?: ViewGroup.LayoutParams(WRAP_CONTENT, WRAP_CONTENT)).apply { gravity = where })

    fun glyph(name: String, key: String, size: Int = 20) = glyph(name, color(key), size)

    fun glyph(name: String, tint: Int, size: Int = 20) = ImageView(this).apply {
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        scaleType = ImageView.ScaleType.FIT_XY
        mark(this, name, tint)
    }

    fun mark(view: ImageView, name: String, key: String) = mark(view, name, color(key))

    fun mark(view: ImageView, name: String, tint: Int): Boolean {
        view.setColorFilter(tint, PorterDuff.Mode.SRC_IN)
        if (view.contentDescription == name) return false
        view.contentDescription = name
        view.setImageDrawable(Glyph(name, symbols))
        return true
    }

    fun glide(view: View, time: Long = ENTER) = view.animate().setStartDelay(0).setDuration(time).setInterpolator(ease)

    private fun scale(to: Float, time: Long) = AnimatorSet().apply {
        playTogether(ObjectAnimator.ofFloat(null, View.SCALE_X, to), ObjectAnimator.ofFloat(null, View.SCALE_Y, to))
        duration = time
        interpolator = ease
    }

    fun bounce(amount: Float) = StateListAnimator().apply {
        addState(intArrayOf(android.R.attr.state_pressed), scale(amount, GLIDE))
        addState(intArrayOf(), scale(1f, ENTER))
    }

    fun <T : View> press(view: T, amount: Float = 0.96f, act: () -> Unit): T = view.apply {
        stateListAnimator = bounce(amount)
        setOnClickListener {
            it.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
            act()
        }
    }

    fun button(view: View, act: () -> Unit) = press(
        FrameLayout(this).apply {
            minimumWidth = dp(44)
            minimumHeight = dp(44)
            put(view)
        },
        0.8f,
        act,
    )

    fun meter() = FrameLayout(this).apply {
        background = round("fgMuted").apply { setColor(fill("fgMuted", 0x33)) }
        clipToOutline = oneui
        addView(View(this@Home).apply { pivotX = 0f; scaleX = 0f; background = round("accent") }, MATCH_PARENT, MATCH_PARENT)
    }

    fun level(meter: FrameLayout, fraction: Float, key: String = "accent") {
        val bar = meter.getChildAt(0)
        tint(bar, key)
        glide(bar, MORPH).scaleX(fraction.coerceIn(0f, 1f)).start()
    }

    fun busy(view: View, on: Boolean) {
        val running = view.tag as? ValueAnimator
        if (on == (running != null)) return
        if (on) {
            view.tag = ObjectAnimator.ofFloat(view, View.ALPHA, 1f, 0.3f).apply {
                duration = 700
                repeatMode = ValueAnimator.REVERSE
                repeatCount = ValueAnimator.INFINITE
                start()
            }
        } else {
            running?.cancel()
            view.tag = null
            view.alpha = 1f
        }
    }

    private fun bump(view: View) {
        view.scaleX = 0.6f
        view.scaleY = 0.6f
        glide(view, MORPH).scaleX(1f).scaleY(1f).start()
    }

    fun rise(group: ViewGroup, from: Int) {
        for (i in 0 until group.childCount) {
            val child = group.getChildAt(i)
            child.alpha = 0f
            child.translationX = from * dp(SHIFT).toFloat()
            glide(child).setStartDelay(minOf(i, CAP) * STAGGER).alpha(1f).translationX(0f).start()
        }
    }

    private fun rows(view: View): ViewGroup? {
        val body = (view as? ViewGroup)?.getChildAt(1) ?: return null
        val rows = if (body is ScrollView) body.getChildAt(0) as? ViewGroup else body as? ViewGroup
        return if (rows?.tag == HEADED) rows.getChildAt(1) as? ViewGroup else rows
    }

    fun veil(alpha: Int) = fill("bgDim", if (solid || oneui) 0xff else alpha)

    fun title(value: String) = line(if (oneui) 22f else 28f, "fg", value).apply { typeface = heavy }

    fun empty(icon: String, label: String) = column(
        glyph(icon, "fgMuted", 48).apply { alpha = 0.6f },
        text(13f, "fgMuted", label).below(12),
    ).apply {
        gravity = Gravity.CENTER_HORIZONTAL
        setPadding(0, dp(56), 0, 0)
    }

    private fun icon(size: Int) = ImageView(this).apply {
        scaleType = ImageView.ScaleType.FIT_XY
        val inset = dp(if (oneui) size * 2 / 9 else size * 3 / 22)
        setPadding(inset, inset, inset, inset)
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        tag = size
    }

    private fun render(layer: Drawable, inset: Int): IntArray {
        val full = Bitmap.createBitmap(GRID, GRID, Bitmap.Config.ARGB_8888)
        layer.setBounds(-inset, -inset, GRID + inset, GRID + inset)
        layer.draw(Canvas(full))
        return IntArray(GRID * GRID).also { full.getPixels(it, 0, GRID, 0, 0, GRID, GRID) }
    }

    private fun far(a: Int, b: Int) =
        abs(Color.red(a) - Color.red(b)) + abs(Color.green(a) - Color.green(b)) + abs(Color.blue(a) - Color.blue(b)) > 96

    private fun pixels(icon: Drawable): Bitmap {
        val adaptive = icon as? AdaptiveIconDrawable
        val layer = render(adaptive?.monochrome ?: adaptive?.foreground ?: icon, if (adaptive == null) 0 else GRID / 4)
        val whole = layer.count { Color.alpha(it) > 127 } < layer.size * 0.03
        val top = if (whole) render(icon, 0) else layer
        val solid = BooleanArray(top.size) { Color.alpha(top[it]) > 127 }
        var shape = solid
        if (whole || adaptive?.monochrome == null) {
            val under = adaptive?.background?.takeIf { !whole && solid.count { it } < top.size * 0.85 }?.let { render(it, GRID / 4) }
            val common = top.filterIndexed { i, _ -> solid[i] }.groupingBy { it and 0xf0f0f0 }.eachCount().maxByOrNull { it.value }?.key ?: 0
            val cut = BooleanArray(top.size) { solid[it] && far(top[it], under?.get(it) ?: common) }
            if (cut.count { it } > top.size * 0.03) shape = cut
        }
        return Bitmap.createBitmap(IntArray(top.size) { if (shape[it]) Color.WHITE else Color.TRANSPARENT }, GRID, GRID, Bitmap.Config.ARGB_8888)
    }

    private fun draw(box: ImageView, app: App) {
        box.background = if (oneui) {
            lift(GradientDrawable(), color("bgAlt")).apply {
                cornerRadius = dp(box.tag as Int) * 0.32f
            }.also { box.elevation = dp(2).toFloat() }
        } else {
            frame()
        }
        box.setImageDrawable(BitmapDrawable(resources, app.pixels).apply { isFilterBitmap = false })
        box.setColorFilter(color("accent"), PorterDuff.Mode.SRC_IN)
    }

    private fun build() {
        val theme = JSONObject(prefs.getString(PREFS, null) ?: "{}")
        colors = COLORS.associateWith {
            val fallback = if (it.startsWith("bg")) Color.BLACK else if (it == "border") Color.DKGRAY else Color.WHITE
            runCatching { Color.parseColor(theme.getString(it)) }.getOrDefault(fallback)
        }
        val dark = Color.luminance(color("bgDim")) < 0.5f
        val bg = runCatching { Color.parseColor(theme.getString("bg")) }.getOrDefault(mix(color("bgDim"), color("bgAlt"), 0.5f))
        colors = colors + mapOf(
            "page" to color("bgDim"),
            "card" to if (dark) mix(bg, color("bgAlt"), 0.35f) else bg,
        )
        name = theme.optString("name")
        oneui = prefs.getString(DESIGN, "oneui") != "bare"
        solid = theme.optString("look") == "solid"
        backdrop = if (solid || oneui) null else BitmapFactory.decodeFile(File(filesDir, BACKDROP).path)
        if (name == switching) switching = null
        face = if (oneui) Typeface.DEFAULT else font(theme.optString("font"))
        val open = stack.map { it.key }
        stack.clear()

        val hour = clock("HH:mm", if (oneui) 58f else 54f, "fg").apply { if (oneui) typeface = Typeface.create(Typeface.DEFAULT, 300, false) }
        val time = press(tile(hour, clock(if (oneui) "EEE, d MMMM" else "EEE d MMMM", if (oneui) 15f else 14f, "fgMuted")), 0.97f) {
            runCatching { startActivity(Intent(AlarmClock.ACTION_SHOW_ALARMS)) }
        }
        sky = glyph("cloud", "fgMuted", 36)
        degrees = text(24f, "fg", "--").below(6)
        spread = text(11f, "fgMuted").apply { gravity = Gravity.CENTER_HORIZONTAL }
        val weather = press(tile(sky, degrees, spread).apply { gravity = Gravity.CENTER }, 0.97f) { go("weather") }

        power = glyph("battery-medium", "accent", 14)
        meters = List(3) { meter() to text(11f, "fgMuted").after(6) }
        val system = press(
            tile(
                LinearLayout(this).apply {
                    for ((i, icon) in listOf(power, glyph("memory-stick", "accent", 14), glyph("hard-drive", "accent", 14)).withIndex()) {
                        val (bar, value) = meters[i]
                        addView(
                            column(strip(icon, value), bar.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(if (oneui) 6 else 3)) }.below(8)),
                            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { if (i > 0) marginStart = dp(16) },
                        )
                    }
                },
            ),
            0.97f,
        ) { go("system") }

        agenda = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        val plans = press(tile(agenda), 0.97f) {
            if (checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED) {
                day = LocalDate.now()
                go("agenda")
            } else {
                requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR), 1)
            }
        }

        due = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val todo = press(tile(due), 0.97f) { go("deadlines") }

        cover = ImageView(this).apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(44)).apply { marginEnd = dp(12) }
            if (oneui) {
                background = round("bgAlt", 12)
                clipToOutline = true
            }
        }
        track = line(14f, "fg")
        artist = line(12f, "fgMuted")
        toggle = glyph("play", "accent", 20)
        val prev = glyph("skip-back", "accent", 20)
        val next = glyph("skip-forward", "accent", 20)
        keys = listOf(prev, toggle, next)
        progress = meter()
        val words = column(track, artist).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) }
        val playing = press(
            tile(
                strip(
                    cover,
                    words,
                    button(prev) { transport { it.skipToPrevious() } },
                    button(toggle) { playPause() },
                    button(next) { transport { it.skipToNext() } },
                ),
            ),
            0.97f,
        ) { if (granted()) go("player") else startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) }
        if (oneui) {
            words.addView(progress.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(3)) }.below(6))
            playing.setPadding(dp(18), dp(10), dp(18), dp(10))
        } else {
            playing.addView(progress.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(2)) }.below(10))
        }

        screen = glyph("monitor", "fgMuted", 20)
        link = if (oneui) {
            FrameLayout(this).apply {
                background = dot("fgMuted").apply { setColor(mix(color("card"), color("fgMuted"), 0.22f)) }
                layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
                put(screen)
            }
        } else {
            View(this).apply {
                background = dot("fgMuted")
                layoutParams = LinearLayout.LayoutParams(dp(3), MATCH_PARENT)
            }
        }
        way = line(if (oneui) 13f else 12f, "fgMuted")
        val pc = press(quick(link, line(15f, "fg", say("PC")).apply { typeface = heavy }, way), 0.96f) { connect() }
        scheme = line(15f, "fg")
        chips = strip().apply {
            for (key in listOf("accent") + SWATCHES) addView(View(this@Home).apply { background = dot(key) }, LinearLayout.LayoutParams(dp(if (oneui) 10 else 8), dp(if (oneui) 10 else 8)).apply { marginEnd = dp(if (oneui) 4 else 3) })
        }
        val look = press(
            quick(
                View(this).apply {
                    setBackgroundColor(color("accent"))
                    layoutParams = LinearLayout.LayoutParams(dp(3), MATCH_PARENT)
                    if (oneui) visibility = View.GONE
                },
                scheme.apply { typeface = heavy },
                chips.below(6),
            ),
            0.96f,
        ) { look(0) }

        ripple = Ripple(this).apply { cell = 3 * resources.displayMetrics.density }
        gate = line(13f, "fg").apply {
            maxWidth = resources.displayMetrics.widthPixels - dp(72)
        }
        ripple.hole = gate
        flow = meter().apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(6)) }.below(8)
        cardTitle = line(13f, "fg")
        heroNum = text(22f, "fg")
        heroUnit = line(12f, "fgMuted").after(8)
        heroRow = strip(heroNum, heroUnit).apply { gravity = Gravity.BOTTOM; isBaselineAligned = true }.below(2)
        card = column(cardTitle, heroRow, flow).apply {
            setPadding(dp(12), dp(8), dp(12), dp(8))
            visibility = View.GONE
        }
        well = FrameLayout(this).apply {
            background = frame()
            clipToOutline = oneui
            minimumHeight = dp(if (oneui) 64 else 76)
            addView(ripple, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT).apply { setMargins(dp(2), dp(2), dp(2), dp(2)) })
            put(gate)
            addView(card, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER_VERTICAL))
        }
        sweep = Sweep(well)
        val portal = press(well, 0.97f) { portal() }

        val bar = press(tile(strip(glyph("search", "fgMuted", 16), text(15f, "fgMuted", say("Search")).after(10))).apply { if (oneui) background = round("card") }, 0.98f) { open() }
        edits = strip(pill(say("Add widget"), false) { widgets() }, pill(say("New page"), false) { extend() }.after(8), space(), pill(say("Done"), true) { board.edit(false) }).apply {
            visibility = View.GONE
            setPadding(0, dp(8), 0, dp(4))
        }
        cards = listOf(
            Widget("clock", say("Clock"), "clock-4", 3, 4, time, 2),
            Widget("weather", say("Weather"), "sun", 2, 2, weather, 2),
            Widget("system", say("System"), "cpu", 3, 6, system),
            Widget("agenda", say("Agenda"), "calendar", 3, 6, plans),
            Widget("deadlines", say("Deadlines"), "list-todo", 3, 6, todo, 2),
            Widget("remote", say("Remote"), "presentation", 4, 6, remoteTile()),
            Widget("media", say("Media"), "music", 4, 6, playing),
            Widget("portal", say("Portal"), "radio", 3, 6, portal),
            Widget("pc", say("PC"), "monitor", 2, 3, pc),
            Widget("theme", say("Theme"), "palette", 2, 3, look),
        )
        pager = Pages(this) { bead() }
        beads = strip().apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(6), 0, dp(2))
        }
        paginate(0)
        home = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(pager, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(beads, MATCH_PARENT, WRAP_CONTENT)
            addView(edits, MATCH_PARENT, WRAP_CONTENT)
            if (!oneui) addView(bar)
        }

        val clear = button(glyph("x", "fgMuted", 14)) { query.text.clear() }.apply { visibility = View.GONE }
        query = EditText(this).apply {
            background = null
            hint = say("Search")
            textSize = 16f
            typeface = face
            setTextColor(color("fg"))
            setHintTextColor(color("fgMuted"))
            textCursorDrawable = GradientDrawable().apply {
                setColor(color("accent"))
                setSize(dp(2), 0)
            }
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            imeOptions = EditorInfo.IME_ACTION_GO
            setPadding(dp(10), dp(12), dp(10), dp(12))
            setOnEditorActionListener { _, _, _ ->
                shown.firstOrNull()?.let(::launch)
                true
            }
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}

                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}

                override fun afterTextChanged(s: Editable?) {
                    clear.visibility = if (s.isNullOrEmpty()) View.GONE else View.VISIBLE
                    filter()
                }
            })
        }
        grid = GridView(this).apply {
            adapter = cells
            numColumns = if (oneui) 5 else 4
            verticalSpacing = dp(if (oneui) 20 else 16)
            selector = ColorDrawable(Color.TRANSPARENT)
            isVerticalScrollBarEnabled = false
            setPadding(0, dp(18), 0, 0)
            clipToPadding = false
            setOnItemClickListener { _, _, i, _ -> launch(shown[i]) }
            setOnItemLongClickListener { view, _, i, _ ->
                view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                menu(shown[i])
                true
            }
        }
        drawer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            isClickable = true
            background = frost(veil(0xf0))
            addView(
                strip(glyph("search", "fgMuted", 16), query.apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) }, clear).apply {
                    background = if (oneui) round("card") else frame()
                    setPadding(dp(14), 0, dp(4), 0)
                },
                MATCH_PARENT,
                WRAP_CONTENT,
            )
            addView(grid, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        }

        val margin = (minOf(resources.displayMetrics.widthPixels, resources.displayMetrics.heightPixels) * 0.08f).roundToInt() - dp(12)
        options = column().apply {
            if (oneui) {
                background = frame()
                isClickable = true
                setPadding(dp(24), dp(24), dp(24), dp(12))
            } else {
                setPadding(margin, margin * 3 / 4, margin, margin * 3 / 5)
            }
        }
        sheet = FrameLayout(this).apply {
            visibility = View.GONE
            background = if (oneui) ColorDrawable(Color.argb(0x80, 0, 0, 0)) else frost(veil(0xd6))
            setOnClickListener { hide() }
            if (oneui) addView(options, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM)) else addView(options, MATCH_PARENT, MATCH_PARENT)
        }

        root = FrameLayout(this).apply {
            addView(home)
            addView(drawer)
            addView(sheet)
            setOnApplyWindowInsetsListener { _, insets ->
                bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
                (listOf(home, drawer, sheet) + stack.map { it.view }).forEach(::pad)
                insets
            }
        }
        setContentView(root)
        val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.insetsController?.setSystemBarsAppearance(if (Color.luminance(color("bgDim")) > 0.5f) light else 0, light)
        pin()
        refresh()
        for (key in open) screen(key)?.let { push(it, false) }
    }

    private fun pad(view: View) = view.setPadding(bars.left + dp(12), bars.top + dp(12), bars.right + dp(12), bars.bottom + dp(12))

    private fun screen(key: String): Screen? =
        when (key) {
            "weather" -> weatherScreen()
            "system" -> systemScreen()
            "agenda" -> agendaScreen()
            "deadlines" -> deadlinesScreen()
            "remote" -> remoteScreen()
            "touchpad" -> touchpadScreen()
            "week" -> weekScreen()
            "player" -> playerScreen()
            "appearance" -> appearanceScreen()
            else -> null
        }

    fun go(key: String) {
        if (stack.lastOrNull()?.key != key) screen(key)?.let(::push)
    }

    private fun push(screen: Screen, animate: Boolean = true) {
        val below = stack.lastOrNull()?.view ?: home
        stack += screen
        pad(screen.view)
        root.addView(screen.view, root.indexOfChild(sheet))
        if (screen.key == "week") requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
        if (!animate) {
            below.visibility = View.INVISIBLE
            return
        }
        screen.view.alpha = 0f
        glide(screen.view).alpha(1f).start()
        if (screen.key != "week") rows(screen.view)?.let { rise(it, 1) }
        glide(below, MORPH).scaleX(0.96f).scaleY(0.96f).alpha(0f).withEndAction { below.visibility = View.INVISIBLE }.start()
    }

    fun pop() {
        val top = stack.removeLastOrNull() ?: return
        val below = stack.lastOrNull()?.view ?: home
        below.visibility = View.VISIBLE
        glide(below, MORPH).scaleX(1f).scaleY(1f).alpha(1f).start()
        (if (below === home) home else rows(below))?.let { rise(it, -1) }
        if (top.key == "week") requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        glide(top.view, EXIT).alpha(0f).translationX(top.view.translationX + dp(SHIFT)).withEndAction { root.removeView(top.view) }.start()
        if (stack.isEmpty()) refresh() else stack.last().update()
    }

    fun back() {
        when {
            sheet.visibility == View.VISIBLE -> hide()
            board.editing -> board.edit(false)
            stack.isNotEmpty() -> pop()
            drawer.visibility == View.VISIBLE -> close()
        }
    }

    private fun lean(progress: Float, settle: Boolean = false) {
        val view = when {
            sheet.visibility == View.VISIBLE -> options
            stack.isNotEmpty() -> stack.last().view
            drawer.visibility == View.VISIBLE -> drawer
            else -> return
        }
        when {
            settle -> glide(view).translationX(0f).translationY(0f).scaleX(1f).scaleY(1f).start()
            view !== drawer -> {
                view.translationX = progress * dp(56)
                view.scaleX = 1 - progress * 0.05f
                view.scaleY = view.scaleX
            }
            else -> view.translationY = progress * dp(80)
        }
    }

    fun land() {
        hide()
        board.edit(false)
        pager.show(0)
        close()
        if (stack.isEmpty()) return
        while (stack.size > 1) root.removeView(stack.removeAt(stack.lastIndex).view)
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        pop()
    }

    fun refresh() {
        val stats = stats()
        val key = when {
            stats.charging -> "success"
            stats.battery <= 15 -> "error"
            else -> "accent"
        }
        mark(
            power,
            when {
                stats.charging -> "battery-charging"
                stats.battery <= 15 -> "battery-warning"
                stats.battery <= 40 -> "battery-low"
                stats.battery <= 80 -> "battery-medium"
                else -> "battery-full"
            },
            key,
        )
        val fractions = listOf(stats.battery / 100f, stats.memory.toFloat() / stats.memoryTotal, stats.disk.toFloat() / stats.diskTotal)
        for ((i, fraction) in fractions.withIndex()) {
            val (bar, value) = meters[i]
            level(bar, fraction, if (i == 0) key else "accent")
            value.text = "${(fraction * 100).roundToInt()}%"
        }
        agendaTile()
        dueTile()
        weatherTile()
        val waiting = pending()
        scheme.text = cap(waiting?.let { "$it\u2026" } ?: name)
        scheme.setTextColor(color(if (waiting == null) "fg" else "fgMuted"))
        busy(chips, waiting != null)
        portalTile()
        beam.look()
        live()
        stack.lastOrNull()?.update?.invoke()
        Thread {
            val route = when {
                tether().isNotEmpty() -> say("USB tether")
                online() -> say("Tailnet")
                else -> null
            }
            runOnUiThread {
                val key = if (route == null) "fgMuted" else if (route == say("USB tether")) "success" else "accent"
                if (oneui) {
                    (link.background as GradientDrawable).setColor(mix(color("card"), color(key), 0.22f))
                    mark(screen, "monitor", key)
                } else {
                    tint(link, key)
                }
                way.text = route ?: say("Offline")
                remoteState(route?.let { it == say("USB tether") })
            }
        }.start()
        weather(false)
        deadlines(false)
    }

    private fun portalTile() {
        if (!::ripple.isInitialized || grabbing) return
        if (portalPhase == "" || portalPhase == beam.phase || !sweep.ready || !well.isShown || well.width == 0) return paintPortal()
        grabbing = true
        sweep.stop()
        ripple.visibility = View.INVISIBLE
        well.postOnAnimation { well.postOnAnimation { grabPortal() } }
    }

    private fun grabPortal() {
        val at = IntArray(2).also(well::getLocationInWindow)
        val old = Bitmap.createBitmap(well.width, well.height, Bitmap.Config.ARGB_8888)
        PixelCopy.request(window, Rect(at[0], at[1], at[0] + well.width, at[1] + well.height), old, { result ->
            grabbing = false
            if (result != PixelCopy.SUCCESS) return@request paintPortal()
            sweep.start(old, color("accent"), 3 * resources.displayMetrics.density) {
                if (beam.card) return@start
                ripple.alpha = 0f
                ripple.visibility = View.VISIBLE
                glide(ripple, MORPH).alpha(1f).start()
            }
            paintPortal()
        }, handler)
    }

    private fun paintPortal() {
        portalPhase = beam.phase
        val hot = beam.live
        val dead = !beam.visible && !hot
        val ink = color(if (dead) "fgMuted" else "accent") and 0xffffff or ((if (hot) 0.9f else 0.25f) * 255).roundToInt().shl(24)
        if (ripple.tag != ink) {
            ripple.tag = ink
            inking?.cancel()
            inking = ValueAnimator.ofArgb(ripple.ink, ink).apply {
                duration = MORPH
                interpolator = ease
                addUpdateListener { ripple.ink = it.animatedValue as Int }
                start()
            }
        }
        ripple.fast = hot
        edge(well.background as GradientDrawable, if (hot) "accent" else if (oneui) null else "border")
        gate.text = cap(beam.line())
        gate.setTextColor(color(if (beam.phase == "failed") "error" else if (dead) "fgMuted" else "fg"))
        busy(gate, beam.phase == "waiting" || beam.phase == "looking")
        val boxed = beam.card
        ripple.visibility = if (boxed || sweep.running) View.INVISIBLE else View.VISIBLE
        gate.visibility = if (boxed) View.GONE else View.VISIBLE
        card.visibility = if (boxed) View.VISIBLE else View.GONE
        if (!boxed) return
        if (beam.bad) edge(well.background as GradientDrawable, "error")
        cardTitle.text = cap(beam.title())
        cardTitle.setTextColor(color(if (beam.bad) "error" else "fg"))
        val hero = beam.hero()
        heroRow.visibility = if (hero == null) View.GONE else View.VISIBLE
        hero?.let { (num, unit) ->
            heroNum.text = num
            heroUnit.text = unit
        }
        val moving = beam.phase == "waiting" || beam.phase == "sending"
        flow.visibility = if (moving) View.VISIBLE else View.GONE
        if (moving) level(flow, if (beam.phase == "waiting") 1f else beam.fraction())
        busy(flow, beam.phase == "waiting")
    }

    private fun portal() {
        when {
            beam.phase == "sending" -> beam.cancel()
            beam.live -> {}
            !beam.visible -> beam.look(true)
            else -> startActivityForResult(
                Intent(Intent.ACTION_GET_CONTENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true),
                PICK,
            )
        }
    }

    private fun shared(intent: Intent?) {
        val uris = when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE -> intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> return
        }
        offer(uris, intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty())
    }

    private fun offer(uris: List<Uri>, text: String) {
        Thread {
            val files = uris.mapNotNull(::item)
            val items = files.ifEmpty { if (text.isBlank()) emptyList() else listOf(message(text)) }
            runOnUiThread {
                if (items.isEmpty()) return@runOnUiThread
                val what = when {
                    files.isEmpty() -> "\"${text.trim().take(40)}\""
                    items.size > 1 -> "${items.size} files"
                    else -> items[0].name
                }
                if (beam.send(items, what)) swallow(what)
            }
        }.start()
    }

    private fun item(uri: Uri): Item? {
        var name: String? = null
        var size = -1L
        runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
                if (it.moveToFirst()) {
                    name = it.getString(0)
                    if (!it.isNull(1)) size = it.getLong(1)
                }
            }
        }
        if (size < 0) size = runCatching { contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } }.getOrNull() ?: -1
        if (size < 0) return null
        return Item(name ?: uri.lastPathSegment ?: "file", size, contentResolver.getType(uri) ?: "application/octet-stream", null) {
            contentResolver.openInputStream(uri) ?: throw java.io.FileNotFoundException(uri.toString())
        }
    }

    private fun message(text: String): Item {
        val bytes = text.toByteArray()
        return Item("message.txt", bytes.size.toLong(), "text/plain", text.take(4096)) { ByteArrayInputStream(bytes) }
    }

    private fun swallow(what: String) {
        val chip = line(12f, "fg", what).apply {
            maxWidth = dp(220)
            setPadding(dp(8), dp(4), dp(8), dp(4))
            background = GradientDrawable().apply {
                setColor(color("bgDim"))
                setStroke(dp(1), color("accent"))
            }
            alpha = 0f
        }
        root.addView(chip, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT))
        chip.post {
            val at = IntArray(2).also(well::getLocationInWindow)
            val base = IntArray(2).also(root::getLocationInWindow)
            val fromX = root.width / 2f - chip.width / 2f
            val fromY = root.height - bars.bottom - dp(96).toFloat()
            val toX = at[0] - base[0] + well.width / 2f - chip.width / 2f
            val toY = at[1] - base[1] + well.height / 2f - chip.height / 2f
            ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 380
                addUpdateListener {
                    val p = it.animatedValue as Float
                    val glide = if (p < 0.5f) 4 * p * p * p else 1 - (-2 * p + 2).pow(3) / 2
                    chip.translationX = fromX + (toX - fromX) * glide
                    chip.translationY = fromY + (toY - fromY) * glide
                    chip.scaleX = 1 - 0.85f * p * p
                    chip.scaleY = chip.scaleX
                    chip.alpha = 1 - p * p
                    if (p >= 1f) chip.post { root.removeView(chip) }
                }
                start()
            }
        }
        ValueAnimator.ofFloat(0f, 2f).apply {
            duration = 420
            interpolator = TimeInterpolator { it * it }
            addUpdateListener { ripple.surge = it.animatedValue as Float }
            start()
        }
    }

    fun stats(): Stats {
        val memory = ActivityManager.MemoryInfo().also { getSystemService(ActivityManager::class.java).getMemoryInfo(it) }
        val disk = StatFs(Environment.getDataDirectory().path)
        val battery = getSystemService(BatteryManager::class.java)
        return Stats(
            memory.totalMem - memory.availMem,
            memory.totalMem,
            disk.totalBytes - disk.availableBytes,
            disk.totalBytes,
            battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
            battery.isCharging,
        )
    }

    fun installed() = apps.size

    private fun agendaTile() {
        agenda.removeAllViews()
        if (checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) {
            agenda.addView(glyph("calendar", "fgMuted", 18))
            agenda.addView(text(14f, "fgMuted", say("Allow calendar")).after(12))
            return
        }
        val now = System.currentTimeMillis()
        val found = events(now, now + 7 * 86_400_000L).filter { it.end > now }
        val next = found.firstOrNull { !it.allDay } ?: found.firstOrNull()
        if (next == null) {
            agenda.addView(glyph("calendar", "fgMuted", 18))
            agenda.addView(text(14f, "fgMuted", say("Free this week")).after(12))
            return
        }
        val today = LocalDate.now()
        val running = next.begin <= now
        val more = found.count { it !== next && !it.allDay && it.on(today) }
        val tint = if (running) "success" else "accent"
        val bar = View(this).apply { background = round(tint) }
        agenda.addView(bar, LinearLayout.LayoutParams(dp(if (oneui) 4 else 3), MATCH_PARENT).apply { marginEnd = dp(12) })
        if (running) busy(bar, true)
        val where = next.where()
        agenda.addView(
            column(line(15f, "fg", next.label()).apply { typeface = heavy }, strip(glyph("map-pin", "fgMuted", 12), line(12f, "fgDim", where).after(6)).below(4).apply { if (where.isBlank()) visibility = View.GONE }),
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f),
        )
        agenda.addView(
            column(
                text(14f, tint, until(next, now)).below(0),
                text(11f, "fgMuted", "+$more today").below(2).apply { if (more == 0) visibility = View.GONE },
            ).apply { gravity = Gravity.END },
            LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = dp(8) },
        )
    }

    private fun until(event: Event, now: Long): String {
        val minutes = (event.begin - now) / 60_000
        return when {
            event.begin <= now -> say("Now")
            minutes < 60 -> say("In ${minutes}m")
            event.on(LocalDate.now()) -> DateFormat.format("HH:mm", event.begin).toString()
            else -> say(DateFormat.format("EEE", event.begin).toString())
        }
    }

    fun forecast(): JSONObject? = runCatching { JSONObject(state.getString("forecast", null)!!) }.getOrNull()

    fun updated() = state.getLong("forecastAt", 0)

    fun weather(force: Boolean) {
        if (fetching || !force && System.currentTimeMillis() - updated() < 1_800_000) return
        fetching = true
        stack.lastOrNull()?.takeIf { it.key == "weather" }?.update?.invoke()
        Thread {
            val body = runCatching { URL(FORECAST).readText() }.getOrNull()
            runOnUiThread {
                fetching = false
                if (body != null) state.edit().putString("forecast", body).putLong("forecastAt", System.currentTimeMillis()).apply()
                weatherTile()
                stack.lastOrNull()?.takeIf { it.key == "weather" }?.update?.invoke()
            }
        }.start()
    }

    fun deadlineList(): List<JSONObject> =
        runCatching { JSONArray(state.getString("deadlines", "[]")).let { list -> List(list.length()) { list.getJSONObject(it) } } }.getOrDefault(emptyList())

    fun deadlinesAt() = state.getLong("deadlinesAt", 0)

    fun deadlines(force: Boolean) {
        val now = System.currentTimeMillis()
        if (syncing || !force && now - dueTried < 600_000) return
        syncing = true
        dueTried = now
        stack.lastOrNull()?.takeIf { it.key == "deadlines" }?.update?.invoke()
        Thread {
            val body = runCatching { Link.run(applicationContext, "deadlines") }.getOrNull()?.takeIf { it.startsWith("[") }
            runOnUiThread {
                syncing = false
                if (body != null) state.edit().putString("deadlines", body).putLong("deadlinesAt", System.currentTimeMillis()).apply()
                dueTile()
                stack.lastOrNull()?.takeIf { it.key == "deadlines" }?.update?.invoke()
            }
        }.start()
    }

    fun sky(code: Int, day: Boolean = true) =
        when (code) {
            0, 1 -> if (day) "sun" else "moon"
            2 -> if (day) "cloud-sun" else "cloud-moon"
            3 -> "cloud"
            45, 48 -> "cloud-fog"
            in 51..57 -> "cloud-drizzle"
            in 61..67, in 80..82 -> "cloud-rain"
            in 71..77, 85, 86 -> "cloud-snow"
            else -> "cloud-lightning"
        }

    private fun weatherTile() {
        runCatching {
            val data = forecast()!!
            val now = data.getJSONObject("current")
            val daily = data.getJSONObject("daily")
            mark(sky, sky(now.getInt("weather_code"), now.optInt("is_day", 1) == 1), "accent")
            degrees.text = "${now.getDouble("temperature_2m").roundToInt()}°"
            spread.text = span(
                "↑${daily.getJSONArray("temperature_2m_max").getDouble(0).roundToInt()}°  " to "fgDim",
                "↓${daily.getJSONArray("temperature_2m_min").getDouble(0).roundToInt()}°" to "fgMuted",
            )
        }.onFailure {
            mark(sky, "cloud", "fgMuted")
            degrees.text = "--"
            spread.text = ""
        }
    }

    private fun granted() =
        Settings.Secure.getString(contentResolver, "enabled_notification_listeners").orEmpty().contains(packageName)

    private fun player(): MediaController? =
        runCatching {
            val sessions = getSystemService(MediaSessionManager::class.java).getActiveSessions(ComponentName(this, Listener::class.java))
            sessions.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING } ?: sessions.firstOrNull { it.packageName == music() } ?: sessions.firstOrNull()
        }.getOrNull()

    fun music() = state.getString("music", "").orEmpty()

    fun label(pkg: String) =
        runCatching { packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString().lowercase() }.getOrNull()

    fun start(pkg: String) {
        if (pkg.isEmpty()) tunes() else packageManager.getLaunchIntentForPackage(pkg)?.let(::startActivity)
    }

    fun playPause() {
        val pkg = music()
        when {
            controller != null -> transport { if (playing()) it.pause() else it.play() }
            pkg.isEmpty() -> tunes()
            else -> resume(pkg)
        }
    }

    private fun resume(pkg: String) {
        val audio = getSystemService(AudioManager::class.java)
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) audio.dispatchMediaKeyEvent(KeyEvent(action, KeyEvent.KEYCODE_MEDIA_PLAY))
        await(pkg, 16)
    }

    private fun await(pkg: String, tries: Int) {
        handler.postDelayed({
            live()
            val mine = controller?.packageName == pkg
            val empty = mine && controller?.playbackState?.state == PlaybackState.STATE_STOPPED && controller?.metadata == null
            when {
                playing() && mine -> Unit
                playing() -> {
                    controller?.transportControls?.pause()
                    bounce(pkg)
                }
                tries == 0 || empty && tries <= 10 -> bounce(pkg)
                else -> await(pkg, tries - 1)
            }
        }, 500)
    }

    private fun bounce(pkg: String) {
        start(pkg)
        settle(pkg, 30)
    }

    private fun settle(pkg: String, tries: Int) {
        handler.postDelayed({
            val session = runCatching {
                getSystemService(MediaSessionManager::class.java).getActiveSessions(ComponentName(this, Listener::class.java)).firstOrNull { it.packageName == pkg }
            }.getOrNull()
            val state = session?.playbackState?.state
            when {
                state == PlaybackState.STATE_PLAYING -> startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                tries == 0 -> Unit
                else -> {
                    if (session?.metadata != null && state != PlaybackState.STATE_BUFFERING && state != PlaybackState.STATE_CONNECTING) session.transportControls.play()
                    settle(pkg, tries - 1)
                }
            }
        }, 500)
    }

    fun tunes() {
        val found = (
            packageManager.queryIntentServices(Intent("android.media.browse.MediaBrowserService"), 0).map { it.serviceInfo.packageName } +
                packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_MUSIC), 0).map { it.activityInfo.packageName }
            ).toSet()
        val choices = apps.filter { it.component.packageName in found && it.component.packageName != packageName }.distinctBy { it.component.packageName }
        val current = music()
        val rows = column()
        for (app in choices) {
            val box = icon(36).apply { if (!oneui) setPadding(dp(4), dp(4), dp(4), dp(4)) }
            draw(box, app)
            rows.addView(
                press(
                    strip(
                        box,
                        line(15f, "fg", app.label).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(14) } },
                        glyph("check", "accent", 18).apply { if (app.component.packageName != current) visibility = View.INVISIBLE },
                    ).apply { setPadding(0, dp(10), 0, dp(10)) },
                    0.98f,
                ) {
                    state.edit().putString("music", app.component.packageName).apply()
                    hide()
                    live()
                },
                MATCH_PARENT,
                WRAP_CONTENT,
            )
        }
        if (choices.isEmpty()) rows.addView(text(15f, "fgMuted", say("No music apps found")))
        show(title(say("Default music app")), rows)
    }

    fun playing() = controller?.playbackState?.state == PlaybackState.STATE_PLAYING

    fun artwork(meta: MediaMetadata?): Bitmap? =
        meta?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART) ?: meta?.getBitmap(MediaMetadata.METADATA_KEY_ART)

    fun position(): Pair<Long, Long> {
        val player = controller ?: return 0L to 0L
        val playback = player.playbackState ?: return 0L to 0L
        val total = player.metadata?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L
        var at = playback.position
        if (playback.state == PlaybackState.STATE_PLAYING) at += ((SystemClock.elapsedRealtime() - playback.lastPositionUpdateTime) * playback.playbackSpeed).toLong()
        return at.coerceIn(0L, maxOf(total, 0L)) to total
    }

    fun transport(act: (MediaController.TransportControls) -> Unit) {
        controller?.transportControls?.let(act)
        handler.postDelayed(::live, 300)
    }

    private fun beat() {
        val (at, total) = position()
        level(progress, if (total > 0) at.toFloat() / total else 0f)
        stack.lastOrNull()?.beat?.invoke()
    }

    fun live() {
        val allowed = granted()
        val player = if (allowed) player() else null
        controller = player
        val meta = player?.metadata
        track.text = when {
            !allowed -> say("Allow access")
            meta == null -> say("Nothing playing")
            else -> meta.getString(MediaMetadata.METADATA_KEY_TITLE).orEmpty()
        }
        track.setTextColor(color(if (meta == null) "fgMuted" else "fg"))
        artist.text = meta?.getString(MediaMetadata.METADATA_KEY_ARTIST).orEmpty()
        artist.visibility = if (artist.text.isEmpty()) View.GONE else View.VISIBLE
        val art = artwork(meta)
        cover.setImageBitmap(art)
        cover.visibility = if (art == null) View.GONE else View.VISIBLE
        progress.visibility = if (meta != null) View.VISIBLE else if (oneui) View.GONE else View.INVISIBLE
        if (mark(toggle, if (playing()) "pause" else "play", "accent")) bump(toggle)
        keys.forEach { (it.parent as View).visibility = if (player == null && it !== toggle) View.GONE else View.VISIBLE }
        toggle.alpha = if (allowed) 1f else 0.35f
        beat()
        handler.removeCallbacks(second)
        if (playing()) handler.postDelayed(second, 1000)
        stack.lastOrNull()?.takeIf { it.key == "player" }?.update?.invoke()
    }

    fun pending() = switching?.takeIf { System.currentTimeMillis() - switchedAt < 90_000 }

    fun thumb(id: String): Bitmap? {
        val file = File(File(filesDir, WALLS), id)
        if (!file.exists()) return null
        val cached = thumbs[id]?.takeIf { it.first == file.lastModified() }
        return cached?.second ?: BitmapFactory.decodeFile(file.path).also { thumbs[id] = file.lastModified() to it }
    }

    fun wallName() = walls.getString("current", "").orEmpty().removePrefix("plates+").substringBeforeLast('.')

    private fun pinned(): List<String> {
        val saved = JSONArray(state.getString("pins", "[]"))
        return List(saved.length(), saved::getString)
    }

    private fun across() = maxOf(1, (resources.displayMetrics.widthPixels - dp(16)) / dp(52))

    private fun place(spot: String): Triple<Int, Int, Int> {
        val parts = spot.split(',').map { it.toIntOrNull() ?: 0 }
        return Triple(parts.getOrElse(0) { 0 }, parts.getOrElse(1) { 0 }, parts.getOrElse(2) { 0 })
    }

    private fun spot(column: Int, line: Int, page: Int) = if (page == 0) "$column,$line" else "$column,$line,$page"

    private fun key(page: Int) = if (page == 0) "board" else "board.$page"

    private fun paginate(at: Int) {
        val editing = boards.firstOrNull()?.editing == true
        boards.clear()
        decks.clear()
        shelves.clear()
        pager.removeAllViews()
        repeat(maxOf(1, state.getInt("pages", 1))) { leaf() }
        if (editing) boards.forEach { it.edit(true) }
        pager.show(at, false)
        pin()
        bead()
    }

    private fun leaf() {
        val page = boards.size
        val placed = boards.flatMap { board -> board.specs.map { it.id } }.toSet()
        val board = Board(this, { state.edit().putString(key(page), it).apply() }, ::editing)
        cards.forEach(board::add)
        val saved = state.getString(key(page), if (page == 0) null else "[]")
        board.load(
            saved?.let { text ->
                val list = runCatching { JSONArray(text) }.getOrDefault(JSONArray())
                JSONArray((0 until list.length()).map(list::getJSONObject).filter { it.optString("id") !in placed }).toString()
            },
        )
        board.send = { id, side -> hand(page, id, side) }
        val deck = scroll(board).apply { overScrollMode = View.OVER_SCROLL_NEVER }
        val shelf = FrameLayout(this).apply { visibility = if (boards.firstOrNull()?.editing == true) View.GONE else View.VISIBLE }
        boards += board
        decks += deck
        shelves += shelf
        pager.addView(
            LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                addView(deck, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
                addView(shelf, MATCH_PARENT, WRAP_CONTENT)
            },
        )
    }

    private fun extend() {
        state.edit().putInt("pages", boards.size + 1).apply()
        leaf()
        if (boards.first().editing) boards.last().edit(true)
        pin()
        pager.show(boards.lastIndex)
        bead()
    }

    private fun hand(from: Int, id: String, side: Int): Boolean {
        val to = from + side
        if (to < 0) return false
        if (to > boards.lastIndex) extend()
        boards[from].drop(id)
        boards[to].put(id)
        pager.show(to)
        return true
    }

    private fun editing(on: Boolean) {
        if (turning) return
        turning = true
        boards.forEach { it.edit(on) }
        turning = false
        shelves.forEach { it.visibility = if (on) View.GONE else View.VISIBLE }
        edits.visibility = if (on) View.VISIBLE else View.GONE
        if (!on) tidy()
    }

    private fun tidy() {
        val spots = JSONObject(state.getString("spots", "{}"))
        val pinned = pinned()
        val used = boards.indices.filter { page -> page == 0 || boards[page].specs.isNotEmpty() || pinned.any { spots.has(it) && place(spots.getString(it)).third == page } }
        if (used.size == boards.size) return
        val edit = state.edit()
        used.forEachIndexed { to, from -> if (to != from) edit.putString(key(to), state.getString(key(from), "[]")) }
        for (page in used.size until boards.size) edit.remove(key(page))
        for (id in pinned) {
            if (!spots.has(id)) continue
            val (column, line, page) = place(spots.getString(id))
            spots.put(id, spot(column, line, maxOf(0, used.indexOf(page))))
        }
        edit.putString("spots", spots.toString()).putInt("pages", used.size).apply()
        paginate(maxOf(0, used.indexOfLast { it <= pager.page }))
    }

    private fun bead() {
        beads.removeAllViews()
        beads.visibility = if (boards.size > 1) View.VISIBLE else View.GONE
        for (page in boards.indices) {
            beads.addView(
                View(this).apply {
                    background = dot(if (page == pager.page) "accent" else "fg")
                    alpha = if (page == pager.page) 1f else 0.4f
                },
                LinearLayout.LayoutParams(dp(6), dp(6)).apply {
                    marginStart = dp(4)
                    marginEnd = dp(4)
                },
            )
        }
    }

    private fun pin() {
        val kept = pinned().mapNotNull { id -> apps.firstOrNull { it.id == id } }
        val spots = JSONObject(state.getString("spots", "{}"))
        val taken = kept.map { spots.optString(it.id) }.filter(String::isNotEmpty).toMutableSet()
        val fields = shelves.map { shelf ->
            shelf.removeAllViews()
            FrameLayout(this).also { shelf.addView(it, FrameLayout.LayoutParams(across() * dp(52) - dp(8), MATCH_PARENT, Gravity.CENTER_HORIZONTAL)) }
        }
        for (app in kept) {
            if (spots.optString(app.id).isEmpty()) {
                val free = generateSequence(0) { it + 1 }.map { spot(it % across(), it / across(), pager.page) }.first { it !in taken }
                taken += free
                spots.put(app.id, free)
            }
            val (column, line, page) = place(spots.getString(app.id))
            val box = icon(44)
            draw(box, app)
            carry(box, app, column, line, page)
            fields[page.coerceIn(0, fields.lastIndex)].addView(
                box,
                FrameLayout.LayoutParams(dp(44), dp(44), Gravity.BOTTOM or Gravity.START).apply {
                    leftMargin = column * dp(52)
                    bottomMargin = line * dp(52) + dp(8)
                },
            )
        }
        state.edit().putString("spots", spots.toString()).apply()
    }

    private fun carry(box: View, app: App, column: Int, line: Int, page: Int) {
        var fromX = 0f
        var fromY = 0f
        var far = false
        val lift = Runnable {
            carrying = true
            box.parent?.requestDisallowInterceptTouchEvent(true)
            glide(box, GLIDE).scaleX(1.15f).scaleY(1.15f).alpha(0.85f).start()
            box.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        }
        box.setOnTouchListener { view, event ->
            val dx = event.rawX - fromX
            val dy = event.rawY - fromY
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    fromX = event.rawX
                    fromY = event.rawY
                    far = false
                    glide(view, GLIDE).scaleX(0.9f).scaleY(0.9f).start()
                    handler.postDelayed(lift, 350)
                }
                MotionEvent.ACTION_MOVE -> {
                    if (abs(dx) + abs(dy) > dp(12) && !far) {
                        far = true
                        if (!carrying) {
                            handler.removeCallbacks(lift)
                            glide(view).scaleX(1f).scaleY(1f).start()
                        }
                    }
                    if (carrying) {
                        view.translationX = dx
                        view.translationY = dy
                    }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    val held = carrying
                    handler.removeCallbacks(lift)
                    carrying = false
                    glide(view).scaleX(1f).scaleY(1f).alpha(1f).translationX(0f).translationY(0f).start()
                    when {
                        held && far -> move(app, column + Math.round(dx / dp(52)), line - Math.round(dy / dp(52)), page)
                        held -> menu(app)
                        !far && event.actionMasked == MotionEvent.ACTION_UP -> launch(app)
                    }
                }
            }
            true
        }
    }

    private fun move(app: App, column: Int, line: Int, page: Int) {
        var to = page
        var at = column
        if (at < 0 && to > 0) {
            to -= 1
            at = across() - 1
        } else if (at >= across()) {
            to += 1
            at = 0
        }
        if (to > boards.lastIndex) extend()
        val spots = JSONObject(state.getString("spots", "{}"))
        val lines = pinned().filter { it != app.id && spots.has(it) }.map { place(spots.getString(it)) }.filter { it.third == to }.map { it.second }
        val spot = spot(at.coerceIn(0, across() - 1), line.coerceIn(0, (lines.maxOrNull() ?: -1) + 1), to)
        val other = pinned().firstOrNull { it != app.id && spots.optString(it) == spot }
        if (other != null) spots.put(other, spots.getString(app.id))
        spots.put(app.id, spot)
        state.edit().putString("spots", spots.toString()).apply()
        pin()
        pager.show(to)
        if (!board.editing) tidy()
    }

    private fun menu(app: App) {
        val pinned = pinned()
        val target = Uri.fromParts("package", app.component.packageName, null)
        val items = listOf<Triple<String, String, () -> Unit>>(
            Triple(if (app.id in pinned) "pin-off" else "pin", say(if (app.id in pinned) "Unpin" else "Pin")) {
                val spots = JSONObject(state.getString("spots", "{}")).apply { remove(app.id) }
                state.edit()
                    .putString("pins", JSONArray(if (app.id in pinned) pinned - app.id else pinned + app.id).toString())
                    .putString("spots", spots.toString())
                    .apply()
                pin()
            },
            Triple("info", say("App info")) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, target)) },
            Triple("trash-2", say("Uninstall")) { startActivity(Intent(Intent.ACTION_DELETE, target)) },
        )
        val box = icon(44)
        draw(box, app)
        val rows = column()
        for ((glyph, label, act) in items) {
            rows.addView(
                press(strip(glyph(glyph, "accent", 20), text(17f, "fg", label).after(16)).apply { setPadding(0, dp(14), 0, dp(14)) }, 0.98f) {
                    hide()
                    act()
                },
                MATCH_PARENT,
                WRAP_CONTENT,
            )
        }
        show(strip(box, title(app.label).after(16)), rows)
    }

    private fun pill(label: String, filled: Boolean, act: () -> Unit) = press(
        line(15f, if (filled) "bgDim" else "fg", label).apply {
            typeface = heavy
            setPadding(dp(20), dp(12), dp(20), dp(12))
            background = round(if (filled) "accent" else "card")
        },
        0.95f,
        act,
    )

    private fun widgets() {
        val rows = column()
        val missing = cards.filter { card -> boards.none { board -> board.specs.any { it.id == card.id } } }
        if (missing.isEmpty()) rows.addView(text(15f, "fgMuted", say("Every widget is already on the home screen.")))
        for (widget in missing) {
            rows.addView(
                press(strip(glyph(widget.icon, "accent", 20), text(17f, "fg", widget.label).after(16)).apply { setPadding(0, dp(14), 0, dp(14)) }, 0.98f) {
                    hide()
                    board.put(widget.id)
                },
                MATCH_PARENT,
                WRAP_CONTENT,
            )
        }
        show(title(say("Add widget")), rows)
    }

    private fun show(title: View, rows: LinearLayout) {
        options.removeAllViews()
        options.addView(title)
        options.addView(scroll(rows).below(20), MATCH_PARENT, WRAP_CONTENT)
        options.translationX = 0f
        options.translationY = 0f
        options.scaleX = 1f
        options.scaleY = 1f
        options.alpha = 1f
        sheet.visibility = View.VISIBLE
        sheet.alpha = 0f
        glide(sheet).alpha(1f).start()
        if (oneui) {
            options.translationY = dp(48).toFloat()
            glide(options, MORPH).translationY(0f).start()
        }
        rise(rows, -1)
    }

    private fun hide(animate: Boolean = true) {
        if (sheet.visibility != View.VISIBLE) return
        if (!animate) {
            sheet.animate().cancel()
            sheet.visibility = View.GONE
            return
        }
        glide(sheet, EXIT).alpha(0f).withEndAction { sheet.visibility = View.GONE }.start()
        if (oneui) glide(options, EXIT).translationY(options.translationY + dp(48)).start() else glide(options, EXIT).translationX(options.translationX + dp(SHIFT)).start()
    }

    private fun switch(theme: String) {
        if (theme == name) return
        termux("pc", tether(), "theme", theme)
        switching = theme
        switchedAt = System.currentTimeMillis()
        refresh()
    }

    fun choose(theme: String) = switch(theme)

    fun redesign() {
        prefs.edit().putString(DESIGN, if (oneui) "bare" else "oneui").apply()
        contentResolver.notifyChange(THEME, null)
    }

    fun wallpapers() {
        val have = File(filesDir, WALLS).list().orEmpty().filter(ID::matches)
        walls.edit().putString("status", "syncing").apply()
        termux("pc", tether(), "walls", *have.toTypedArray())
    }

    fun look(page: Int) {
        tab = page
        wallpapers()
        go("appearance")
    }

    fun pick(id: String) {
        termux("pc", tether(), "wall", id)
        walls.edit().putString("current", id).apply()
        if (stack.lastOrNull()?.key == "appearance") pop()
    }

    private fun termux(script: String, vararg args: String, session: Boolean = false) {
        val run = Intent("com.termux.RUN_COMMAND")
            .setClassName(TERMUX, "$TERMUX.app.RunCommandService")
            .putExtra("$TERMUX.RUN_COMMAND_PATH", "/data/data/$TERMUX/files/usr/bin/bash")
            .putExtra("$TERMUX.RUN_COMMAND_ARGUMENTS", arrayOf("-c", assets.open(script).bufferedReader().use { it.readText() }, script, *args))
            .putExtra("$TERMUX.RUN_COMMAND_BACKGROUND", !session)
        if (session) run.putExtra("$TERMUX.RUN_COMMAND_SESSION_ACTION", "0")
        runCatching { startForegroundService(run) }
    }

    private fun tether(): String =
        runCatching {
            NetworkInterface.getNetworkInterfaces().asSequence()
                .filter { it.isUp && Regex("rndis|usb|ncm").containsMatchIn(it.name) }
                .flatMap { it.inetAddresses.asSequence() }
                .firstOrNull { it is Inet4Address }
                ?.hostAddress
        }.getOrNull().orEmpty()

    private fun online() =
        getSystemService(ConnectivityManager::class.java).run { getNetworkCapabilities(activeNetwork) }
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true

    private fun connect() {
        termux("pc", tether(), session = true)
        packageManager.getLaunchIntentForPackage(TERMUX)?.let(::startActivity)
    }

    private fun serve() {
        for (daemon in listOf("sshd", "tailscaled")) termux("serve", daemon)
    }

    fun open() {
        if (drawer.visibility == View.VISIBLE) return
        drawer.visibility = View.VISIBLE
        drawer.alpha = 0f
        drawer.translationY = dp(SHIFT).toFloat()
        glide(drawer).alpha(1f).translationY(0f).start()
        glide(home, EXIT).alpha(0f).withEndAction { home.visibility = View.INVISIBLE }.start()
        grid.viewTreeObserver.addOnPreDrawListener(
            object : ViewTreeObserver.OnPreDrawListener {
                override fun onPreDraw(): Boolean {
                    grid.viewTreeObserver.removeOnPreDrawListener(this)
                    rise(grid, -1)
                    return true
                }
            },
        )
        query.requestFocus()
        query.post { getSystemService(InputMethodManager::class.java).showSoftInput(query, 0) }
    }

    private fun close(animate: Boolean = true) {
        if (drawer.visibility != View.VISIBLE) return
        query.text.clear()
        query.clearFocus()
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(query.windowToken, 0)
        home.visibility = View.VISIBLE
        if (!animate) {
            drawer.animate().cancel()
            home.animate().cancel()
            drawer.visibility = View.GONE
            home.alpha = 1f
            grid.setSelection(0)
            return
        }
        glide(home).alpha(1f).start()
        glide(drawer, EXIT).alpha(0f).translationY(dp(SHIFT).toFloat()).withEndAction {
            drawer.visibility = View.GONE
            grid.setSelection(0)
        }.start()
    }

    private fun shade() {
        runCatching { Class.forName("android.app.StatusBarManager").getMethod("expandNotificationsPanel").invoke(getSystemService("statusbar")) }
    }

    private fun load(): List<App> =
        packageManager
            .queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map {
                val label = it.loadLabel(packageManager).toString()
                val info = it.activityInfo
                App(label, ComponentName(info.packageName, info.name), pixels(it.loadIcon(packageManager)))
            }
            .sortedBy { it.label.lowercase() }

    private fun launch(app: App) {
        val usage = JSONObject(state.getString("usage", "{}"))
        state.edit().putString("usage", usage.put(app.id, usage.optInt(app.id) + 1).toString()).apply()
        startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .setComponent(app.component)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED),
        )
    }

    private fun filter() {
        val text = query.text.toString().trim()
        val usage = JSONObject(state.getString("usage", "{}"))
        shown = apps.filter { it.label.contains(text, true) }
            .sortedWith(compareBy<App> { text.isNotEmpty() && !it.label.startsWith(text, true) }.thenByDescending { usage.optInt(it.id) })
        cells.notifyDataSetChanged()
    }
}
