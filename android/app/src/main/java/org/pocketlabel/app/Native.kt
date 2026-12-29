package org.pocketlabel.app

import androidx.activity.compose.*
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.OpenDocument
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import java.util.Date
import kotlinx.coroutines.*

private val green = Color(0xff006756)
private val pale = Color(0xffedf5f2)
private val ink = Color(0xff14312d)
private val sub = Color(0xff59706b)
private val curve = RoundedCornerShape(20.dp)
private val borders = listOf("裁切虚线", "细实线", "粗实线", "双线框", "点线框", "圆角框", "四角定位", "无边框")
private val alignments = listOf("靠左", "居中", "靠右")
private val levels = listOf("轻", "适中", "浓")
private val titles = listOf("文档打印", "照片打印", "打印模板")
private val hints = listOf("本地 PDF、Word 文档", "相册照片、截图和图片", "自定义文本、分格打印")
private val icons = listOf(R.drawable.docs, R.drawable.photos, R.drawable.templates)

private class Printer {
    var state by mutableStateOf(listOf("state", "", "", "", "", "5", "0"))
    var status by mutableStateOf("")
    var busy by mutableStateOf(false)
    val found = mutableStateMapOf<String, String>()
    val live
        get() = state[6] == "1"

    val bound
        get() = state[1].isNotEmpty()

    fun event(e: Array<String>) {
        when (e[0]) {
            "state" -> state = e.toList()
            "stage" -> status = e[1]
            "found" -> found[e[1]] = e[2]
            "done" -> {
                status = e[1]
                busy = false
                found.clear()
            }
        }
    }
}

fun install(activity: MainActivity) {
    val printer = Printer()
    activity.listener = MainActivity.Listener { printer.event(it) }
    activity.command("state")
    activity.setContent {
        MaterialTheme(colors = lightColors(primary = green, onSurface = ink)) {
            Surface(Modifier.fillMaxSize(), color = Color(0xfff5f8f7), contentColor = ink) {
                Box(
                    Modifier.safeDrawingPadding().imePadding(),
                    contentAlignment = Alignment.TopCenter,
                ) {
                    Screen(activity, printer)
                }
            }
        }
    }
}

@Composable
private fun Action(
    name: String,
    selected: Boolean = false,
    enabled: Boolean = true,
    click: () -> Unit,
) {
    Button(
        click,
        enabled = enabled,
        shape = RoundedCornerShape(12.dp),
        elevation = null,
        contentPadding = PaddingValues(10.dp, 9.dp),
        colors =
            ButtonDefaults.buttonColors(
                if (selected) green else pale,
                if (selected) Color.White else green,
            ),
    ) {
        Text(name)
    }
}

@Composable
private fun Panel(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().background(Color.White, curve).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        content = content,
    )
}

@Composable
private fun Select(name: String, items: List<String>, index: Int, change: (Int) -> Unit) {
    var show by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(name, Modifier.weight(1f))
        Box {
            Action(items[index] + " ▾") { show = true }
            DropdownMenu(show, { show = false }) {
                items.forEachIndexed { i, label ->
                    DropdownMenuItem({
                        show = false
                        change(i)
                    }) {
                        Text(label)
                    }
                }
            }
        }
    }
}

@Composable
private fun NumberField(name: String, value: Int, range: IntRange, change: (Int) -> Unit) {
    val step = name == "每行枚数" || name == "行数" || name.startsWith("当前页")
    var edit by remember(value) { mutableStateOf(value.toString()) }
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(name, Modifier.weight(1f), fontSize = 14.sp)
        if (step) Action("−", enabled = value > range.first) { change(value - 1) }
        OutlinedTextField(
            edit,
            { s ->
                if (s.isEmpty()) edit = s
                else
                    s.toIntOrNull()?.let {
                        if (it in range) {
                            edit = s
                            change(it)
                        } else if (it < range.first) edit = s
                    }
            },
            Modifier.width(78.dp).onFocusChanged { if (!it.isFocused) edit = value.toString() },
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            isError = edit.toIntOrNull() != value,
        )
        if (step) Action("+", enabled = value < range.last) { change(value + 1) }
    }
}

@Composable
private fun Home(p: Printer, connect: () -> Unit, open: (Int) -> Unit, quit: () -> Unit) {
    Row(
        Modifier.fillMaxWidth()
            .height(170.dp)
            .clip(curve)
            .background(
                Brush.linearGradient(
                    listOf(Color(0xffc9eee3), Color(0xffe4f9d8), Color(0xffa9dfc9))
                )
            )
            .clickable(onClick = connect)
            .padding(start = 18.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("蓝牙打印机", color = green, fontSize = 14.sp)
            Text(
                p.state[3].ifEmpty { p.state[2] }.ifEmpty { "添加打印机" },
                fontSize = 27.sp,
                fontWeight = FontWeight.Bold,
                color = Color(0xff0c5043),
                maxLines = 2,
            )
            Text(
                if (p.live) "已连接 · 查看详情 ›" else if (p.bound) "未连接 · 点击重连 ›" else "点击扫描附近设备 ›",
                fontSize = 13.sp,
                color = sub,
            )
        }
        Image(painterResource(R.drawable.machine), null, Modifier.fillMaxWidth(.5f))
    }
    Text(
        "选择打印类型",
        fontWeight = FontWeight.Bold,
        fontSize = 18.sp,
        modifier = Modifier.padding(top = 12.dp),
    )
    Panel {
        titles.forEachIndexed { i, title ->
            if (i > 0) Divider(color = pale)
            Row(
                Modifier.fillMaxWidth().clickable { open(i) }.padding(vertical = 13.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Image(painterResource(icons[i]), null, Modifier.size(54.dp))
                Column(Modifier.weight(1f)) {
                    Text(title, fontWeight = FontWeight.Bold, fontSize = 18.sp)
                    Text(hints[i], color = sub, fontSize = 14.sp)
                }
                Text("›", color = sub, fontSize = 24.sp)
            }
        }
    }
    TextButton(quit) { Text("退出", color = sub) }
    Text("PocketPrint  ·  v0.3.0", color = sub, fontSize = 13.sp)
}

@Composable
private fun Manager(a: MainActivity, p: Printer, send: (ByteArray) -> Unit) {
    val s = p.state
    var alias by remember(s[3]) { mutableStateOf(s[3]) }
    var forget by remember { mutableStateOf(false) }
    Panel {
        if (p.bound) {
            Text("蓝牙名称  " + s[2])
            Text("蓝牙地址  " + s[1])
            Text(
                "上次连接  " +
                    (s[4].toLongOrNull()?.let {
                        java.text.DateFormat.getDateTimeInstance().format(Date(it * 1000))
                    } ?: "—")
            )
            OutlinedTextField(
                alias,
                { alias = it.take(32) },
                label = { Text("设备别名") },
                singleLine = true,
            )
            Action("保存名称", enabled = !p.busy) { a.command("alias:" + alias.trim()) }
            val times = listOf("1", "5", "15", "30")
            Select("空闲断开", times.map { "$it 分钟" }, times.indexOf(s[5]).coerceAtLeast(0)) {
                a.command("idle:" + times[it])
            }
        }
        if (p.busy) Action("取消连接") { a.command("cancel") }
        else {
            Action(if (p.live) "测试连接" else if (p.bound) "连接打印机" else "扫描附近设备", true) {
                send(byteArrayOf())
            }
            if (p.live) Action("断开连接") { a.command("disconnect") }
            if (p.bound)
                Action(if (forget) "确认解除绑定" else "解除绑定") {
                    if (forget) a.command("forget") else forget = true
                }
        }
        p.found.forEach { (id, name) ->
            Action("$name  " + id.takeLast(8) + " ›") {
                p.found.clear()
                a.command("pick:$id")
            }
        }
    }
}

@Composable
private fun Screen(a: MainActivity, p: Printer) {
    var category by remember { mutableStateOf(-1) }
    var manager by remember { mutableStateOf(false) }
    var draft by remember { mutableStateOf(Draft()) }
    var source by remember { mutableStateOf<Source?>(null) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf<Preview?>(null) }
    val scope = rememberCoroutineScope()
    fun picked(uri: android.net.Uri?) {
        if (uri != null) {
            val mode = draft.mode
            loading = true
            source = null
            draft = draft.copy(page = 1)
            scope.launch {
                try {
                    source = withContext(Dispatchers.IO) { readFile(a, uri, mode) }
                } catch (e: Exception) {
                    error = "无法读取文件，请检查格式和大小（图片、DOCX 限 25 MB）"
                } finally {
                    loading = false
                }
            }
        }
    }
    val picker = rememberLauncherForActivityResult(OpenDocument(), ::picked)
    val gallery = rememberLauncherForActivityResult(PickVisualMedia(), ::picked)
    fun send(data: ByteArray) {
        p.busy = true
        p.status = "正在连接"
        a.send(data)
    }
    fun manage(scan: Boolean) {
        if (p.busy || loading) return
        manager = true
        if (scan && !p.live) send(byteArrayOf())
    }
    fun change(mode: Mode) {
        draft = draft.copy(mode = mode, page = 1, dots = mode == Mode.PHOTO)
        error = ""
        source = null
    }
    fun back() {
        if (loading) return
        if (manager) {
            if (p.busy) a.command("cancel")
            manager = false
        } else if (!p.busy) {
            category = -1
            change(Mode.TEXT)
        }
    }
    BackHandler(manager || category >= 0 || p.busy) { back() }
    val d = draft
    val preview = remember(d, source, category) { mutableStateOf<Preview?>(null) }
    var problem by remember { mutableStateOf("") }
    val currentSource = source
    LaunchedEffect(d, currentSource, category) {
        problem = ""
        if (category >= 0) {
            delay(100)
            try {
                preview.value = withContext(Dispatchers.Default) { render(a, d, currentSource) }
            } catch (e: Exception) {
                problem = if (d.mode == Mode.GRID) "超出 4096 点，请减少行数或字号" else "无法生成预览，请检查文件"
            }
        }
    }
    key(category, manager) {
        Column(
            Modifier.widthIn(max = 580.dp)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 50.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (category < 0 && !manager) {
                    Image(painterResource(R.drawable.brand), null, Modifier.size(35.dp))
                    Text(" 口袋打印", fontSize = 23.sp, fontWeight = FontWeight.Bold)
                } else
                    TextButton({ back() }) {
                        Text("‹ " + if (manager) "设备管理" else titles[category], fontSize = 19.sp)
                    }
                Spacer(Modifier.weight(1f))
                if (!manager)
                    Action(if (p.live) "● 已连接" else "● 设备管理", enabled = !p.busy) { manage(false) }
            }
            if (p.status.isNotEmpty()) Text(p.status, color = green)
            if (manager) Manager(a, p, ::send)
            else if (category < 0)
                Home(
                    p,
                    { manage(true) },
                    {
                        category = it
                        change(listOf(Mode.PDF, Mode.PHOTO, Mode.TEXT)[it])
                    },
                    a::confirmQuit,
                )
            else {
                val modes =
                    when (category) {
                        0 -> listOf(Mode.PDF, Mode.WORD)
                        2 -> listOf(Mode.TEXT, Mode.GRID)
                        else -> emptyList()
                    }
                if (modes.isNotEmpty())
                    Row(
                        Modifier.fillMaxWidth()
                            .background(Color(0xffe3ebe8), RoundedCornerShape(14.dp))
                            .padding(4.dp)
                    ) {
                        modes.forEach { m ->
                            Box(
                                Modifier.weight(1f)
                                    .height(42.dp)
                                    .background(
                                        if (m == d.mode) Color.White else Color.Transparent,
                                        RoundedCornerShape(11.dp),
                                    )
                                    .clickable(enabled = !loading && !p.busy) {
                                        if (m != d.mode) change(m)
                                    },
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    m.title,
                                    color = if (m == d.mode) green else sub,
                                    fontWeight = FontWeight.Bold,
                                )
                            }
                        }
                    }
                if (d.mode == Mode.GRID) GridEditor(d) { draft = it }
                else
                    Panel {
                        if (d.mode == Mode.TEXT) {
                            Text("打印内容     ${d.text.length} / 3000")
                            OutlinedTextField(
                                d.text,
                                { draft = d.copy(text = it.take(3000), page = 1) },
                                Modifier.fillMaxWidth().height(120.dp),
                                placeholder = { Text("输入或粘贴文字，自动按纸宽换行") },
                            )
                            Select("对齐方式", alignments, d.align) { draft = d.copy(align = it) }
                        } else {
                            source?.let { Text(it.name) }
                            if (d.mode == Mode.PHOTO)
                                Action("系统相册", enabled = !loading) {
                                    error = ""
                                    gallery.launch(
                                        PickVisualMediaRequest(PickVisualMedia.ImageOnly)
                                    )
                                }
                            Action(
                                if (loading) "读取中…" else "选择" + d.mode.title,
                                enabled = !loading,
                            ) {
                                error = ""
                                picker.launch(
                                    arrayOf(
                                        when (d.mode) {
                                            Mode.PDF -> "application/pdf"
                                            Mode.WORD -> MainActivity.DOCX_MIME
                                            else -> "image/*"
                                        }
                                    )
                                )
                            }
                            Text(
                                when (d.mode) {
                                    Mode.PDF -> "按原版式缩至纸宽，每次仅打印当前页。"
                                    Mode.WORD -> "DOCX 正文和表格文字按纸宽重排。保留原版式请转 PDF。"
                                    else -> "等比例缩放，支持系统可解码的图片。"
                                },
                                color = sub,
                                fontSize = 13.sp,
                            )
                            if (error != "") Text(error)
                        }
                        if (d.mode == Mode.WORD || d.mode == Mode.TEXT)
                            NumberField("正文字号", d.size, 16..48) {
                                draft = d.copy(size = it, page = 1)
                            }
                        else
                            Select("图像模式", listOf("照片网点", "黑白文字"), if (d.dots) 0 else 1) {
                                draft = d.copy(dots = it == 0)
                            }
                    }
                Panel {
                    NumberField("顶部留白 mm", d.top, 0..20) { draft = d.copy(top = it) }
                    NumberField("底部送纸 mm", d.bottom, 0..20) { draft = d.copy(bottom = it) }
                    if (d.mode != Mode.GRID) {
                        Select("浓度", levels, d.density + 1) { draft = d.copy(density = it - 1) }
                        Text("软件调节深浅，打印头加热功率保持不变。", fontSize = 13.sp, color = sub)
                    }
                }
                if (problem != "") Text(problem)
                val page = preview.value
                if (page != null) {
                    if (page.pages > 1)
                        NumberField("当前页 / ${page.pages}", d.page, 1..page.pages) {
                            draft = d.copy(page = it)
                        }
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("打印预览", Modifier.weight(1f), fontWeight = FontWeight.Bold)
                        Text(
                            "第 ${d.page} 页 · 预计走纸 %.1f mm".format(page.bitmap.height / 8.0) +
                                (if (page.shrunk > 0) " · ${page.shrunk} 格自动缩小" else ""),
                            fontSize = 12.sp,
                            color = sub,
                        )
                    }
                    Box(
                        Modifier.background(Color(0xffdfe8e4), RoundedCornerShape(12.dp))
                            .padding(12.dp)
                            .heightIn(max = 246.dp)
                            .verticalScroll(rememberScrollState())
                    ) {
                        Image(
                            page.bitmap.asImageBitmap(),
                            "打印预览",
                            Modifier.fillMaxWidth().aspectRatio(384f / page.bitmap.height),
                        )
                    }
                } else if (d.mode == Mode.GRID && problem == "") Text("请填写标签或选择可打印的边框")
                Button(
                    onClick = { if (!p.bound) manage(true) else confirm = page },
                    enabled = page != null && !p.busy,
                    modifier = Modifier.fillMaxWidth().height(52.dp),
                    shape = RoundedCornerShape(16.dp),
                ) {
                    Text(if (p.busy) "打印中…" else "连接并打印", fontSize = 16.sp)
                }
                if (p.status.isNotEmpty()) Text(p.status, color = green)
            }
        }
    }
    confirm?.let { page ->
        AlertDialog(
            onDismissRequest = { confirm = null },
            title = { Text("确认打印当前页？") },
            text = { Text("预计走纸 ${page.bitmap.height/8.0} mm，请确保打印机已开机并保持应用在前台。") },
            confirmButton = {
                Action("确认打印", true) {
                    confirm = null
                    send(page.bytes)
                }
            },
            dismissButton = { Action("取消") { confirm = null } },
        )
    }
}

@Composable
private fun GridEditor(d: Draft, update: (Draft) -> Unit) {
    var multi by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf(setOf(0)) }
    var fill by remember(selected) { mutableStateOf("") }
    val rows = d.cells.size / d.cols
    fun resize(cols: Int, n: Int) {
        val count = cols * n
        selected = selected.filter { it < count }.toSet().ifEmpty { setOf(0) }
        update(
            d.copy(
                cols = cols,
                cells = List(count) { d.cells.getOrNull(it) ?: Cell(border = d.border) },
            )
        )
    }
    fun change(f: (Cell) -> Cell) {
        update(d.copy(cells = d.cells.mapIndexed { i, c -> if (i in selected) f(c) else c }))
    }
    fun load(texts: List<String>) {
        update(
            d.copy(
                cells = d.cells.mapIndexed { i, c -> c.copy(text = texts.getOrNull(i).orEmpty()) }
            )
        )
    }
    Panel {
        Row(Modifier.fillMaxWidth()) {
            Text("分格打印", Modifier.weight(1f), fontWeight = FontWeight.Bold)
            Text("${d.cols} × $rows", color = sub)
        }
        NumberField("每行枚数", d.cols, 1..minOf(8, 1000 / rows)) { resize(it, rows) }
        NumberField("行数", rows, 1..1000 / d.cols) { resize(d.cols, it) }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("打印边框", Modifier.weight(1f))
            Switch(d.borders, { update(d.copy(borders = it)) })
        }
        Select("边框风格", borders, d.border) { b ->
            update(
                d.copy(border = b, borders = b != 7, cells = d.cells.map { it.copy(border = b) })
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Action("多选", multi) {
                multi = !multi
                if (!multi) selected = setOf(selected.minOrNull() ?: 0)
            }
            Action("全选") {
                multi = true
                selected = d.cells.indices.toSet()
            }
            Action("取消") { selected = emptySet() }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Action("示例") { load(sample) }
            Action("螺丝套装") { load(kit) }
            Action("清空") { load(emptyList()) }
        }
        LazyColumn(
            Modifier.heightIn(max = 260.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            items(rows) { r ->
                Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    repeat(d.cols) { col ->
                        val i = r * d.cols + col
                        val c = d.cells[i]
                        Box(
                            Modifier.weight(1f)
                                .height(46.dp)
                                .background(
                                    if (i in selected) green else pale,
                                    RoundedCornerShape(7.dp),
                                )
                                .clickable {
                                    selected =
                                        if (!multi) setOf(i)
                                        else if (i in selected) selected - i else selected + i
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                c.text.ifBlank { "${i+1}" },
                                color = if (i in selected) Color.White else green,
                                maxLines = 1,
                                fontSize = 13.sp,
                            )
                        }
                    }
                }
            }
        }
    }
    selected.minOrNull()?.let { index ->
        val c = d.cells[index]
        Panel {
            Text(
                if (multi) "已选 ${selected.size} 格" else "第 ${index+1} 格",
                fontWeight = FontWeight.Bold,
            )
            OutlinedTextField(
                if (multi) fill else c.text,
                { s -> if (multi) fill = s.take(32) else change { it.copy(text = s.take(32)) } },
                Modifier.fillMaxWidth(),
                singleLine = true,
                label = { Text("标签文字") },
            )
            if (multi) Action("批量填入选中格") { change { it.copy(text = fill) } }
            NumberField("字号 px", c.size, 8..100) { v -> change { it.copy(size = v) } }
            NumberField("字符间距 px", c.gap, 0..16) { v -> change { it.copy(gap = v) } }
            Select("对齐", alignments, c.align) { v -> change { it.copy(align = v) } }
            Select("浓度", levels, c.density + 1) { v -> change { it.copy(density = v - 1) } }
            Select("笔画", listOf("粗体", "细体"), if (c.bold) 0 else 1) { v ->
                change { it.copy(bold = v == 0) }
            }
            Select("边框", borders, c.border) { v -> change { it.copy(border = v) } }
            Select("排列", listOf("横排", "竖排"), if (c.vertical) 1 else 0) { v ->
                change { it.copy(vertical = v == 1) }
            }
            Select("旋转", listOf("0°", "90°", "180°", "270°"), c.rotation) { v ->
                change { it.copy(rotation = v) }
            }
        }
    }
}
