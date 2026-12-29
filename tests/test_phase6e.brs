' Suite unitaria Fase 6E: dialogo "¿Sigues viendo?" (60s, reset por tecla, timeout, sin re-disparo).
sub main()
    m.global = invalid

    ' ---- 1. Constantes y helpers puros en UtilPure.brs ----
    check("still countdown 60s", Still_CountdownSec(), 60)

    check("reset key left", Still_IsResetKey("left"), true)
    check("reset key right", Still_IsResetKey("right"), true)
    check("reset key up", Still_IsResetKey("up"), true)
    check("reset key down", Still_IsResetKey("down"), true)
    check("reset key OK", Still_IsResetKey("OK"), true)
    check("reset key ok minuscula", Still_IsResetKey("ok"), true)
    check("reset key back", Still_IsResetKey("back"), true)
    check("reset key espacios", Still_IsResetKey("  Left  "), true)
    check("no reset key play", Still_IsResetKey("play"), false)
    check("no reset key options", Still_IsResetKey("options"), false)
    check("no reset key rewind", Still_IsResetKey("rewind"), false)
    check("no reset key fastforward", Still_IsResetKey("fastforward"), false)
    check("no reset key vacia", Still_IsResetKey(""), false)

    check("nextLeft reset left", Still_NextLeft(12, "left"), 60)
    check("nextLeft reset right", Still_NextLeft(1, "right"), 60)
    check("nextLeft reset OK", Still_NextLeft(3, "OK"), 60)
    check("nextLeft reset back", Still_NextLeft(9, "back"), 60)
    check("nextLeft mantiene con play", Still_NextLeft(12, "play"), 12)
    check("nextLeft mantiene con options", Still_NextLeft(7, "options"), 7)
    check("nextLeft mantiene con vacia", Still_NextLeft(5, ""), 5)
    check("nextLeft clamp negativo", Still_NextLeft(-4, ""), 0)

    t60 = Still_Tick(60)
    check("tick 60->59", t60.left, 59)
    check("tick 60 sin timeout", t60.timedOut, false)
    t2 = Still_Tick(2)
    check("tick 2->1", t2.left, 1)
    check("tick 2 sin timeout", t2.timedOut, false)
    t1 = Still_Tick(1)
    check("tick 1->0", t1.left, 0)
    check("tick 1 dispara timeout", t1.timedOut, true)
    t0 = Still_Tick(0)
    check("tick 0->0", t0.left, 0)
    check("tick 0 no re-dispara timeout", t0.timedOut, false)
    tNeg = Still_Tick(-2)
    check("tick negativo->0", tNeg.left, 0)
    check("tick negativo sin timeout", tNeg.timedOut, false)

    check("shouldShow true cuando flag true y apagado", Still_ShouldShow(true, false), true)
    check("shouldShow false si ya encendido", Still_ShouldShow(true, true), false)
    check("shouldShow false si flag false", Still_ShouldShow(false, false), false)
    check("shouldShow false si flag false y encendido", Still_ShouldShow(false, true), false)

    aLeft = Still_KeyAction("left", 1, 12)
    check("action left index 0", aLeft.index, 0)
    check("action left reset 60", aLeft.left, 60)
    check("action left paint", aLeft.action, "paint")
    check("action left flag reset", aLeft.reset, true)

    aRight = Still_KeyAction("right", 0, 7)
    check("action right index 1", aRight.index, 1)
    check("action right reset 60", aRight.left, 60)
    check("action right paint", aRight.action, "paint")

    aUp = Still_KeyAction("up", 1, 4)
    check("action up conserva index", aUp.index, 1)
    check("action up reset 60", aUp.left, 60)
    check("action up paint", aUp.action, "paint")

    aDown = Still_KeyAction("down", 0, 3)
    check("action down conserva index", aDown.index, 0)
    check("action down reset 60", aDown.left, 60)
    check("action down paint", aDown.action, "paint")

    aOkYes = Still_KeyAction("OK", 0, 2)
    check("action OK en Si elige yes", aOkYes.action, "chooseYes")
    check("action OK en Si reset 60", aOkYes.left, 60)
    check("action OK en Si reason ok", aOkYes.reason, "ok")

    aOkNo = Still_KeyAction("OK", 1, 2)
    check("action OK en No elige no", aOkNo.action, "chooseNo")
    check("action OK en No reset 60", aOkNo.left, 60)

    aBack = Still_KeyAction("back", 0, 9)
    check("action back elige no", aBack.action, "chooseNo")
    check("action back reset 60", aBack.left, 60)
    check("action back reason back", aBack.reason, "back")

    aOther = Still_KeyAction("options", 0, 15)
    check("action ajena no reinicia", aOther.left, 15)
    check("action ajena none", aOther.action, "none")
    check("action ajena reset false", aOther.reset, false)

    ' ---- 2. Flujo de estado en PlayerExtras (sin red ni IO) ----
    m.top = { active: true, stillWatching: true, postActive: false, event: invalid }
    m.statsBox = { visible: false }
    m.skipBtn = { visible: false }
    m.controls = { visible: false }
    m.nextShown = false
    m.nextLeft = -1
    m.stillBox = { visible: true }
    m.stillCount = { text: "" }
    m.stillDefs = []
    m.stillOn = true
    m.stillIndex = 0
    m.stillLeft = Still_CountdownSec()
    Ex_PaintStill()
    check("texto inicial 60 s", m.stillCount.text, "Se detendrá en 60 s")

    ' Decremento por segundo
    Ex_OnSecond_Run()
    check("segundo 1 -> 59", m.stillLeft, 59)
    check("texto 59 s", m.stillCount.text, "Se detendrá en 59 s")
    check("sin evento en 59", m.top.event, invalid)

    Ex_OnSecond_Run()
    check("segundo 2 -> 58", m.stillLeft, 58)

    ' Reset al navegar izquierda/derecha/arriba/abajo
    check("tecla right consumida", Ex_StillKey("right"), true)
    check("right enfoca No", m.stillIndex, 1)
    check("right reinicia 60", m.stillLeft, 60)
    check("right repinta 60 s", m.stillCount.text, "Se detendrá en 60 s")

    Ex_OnSecond_Run()
    Ex_OnSecond_Run()
    check("cuenta baja a 58 tras right", m.stillLeft, 58)

    check("tecla left consumida", Ex_StillKey("left"), true)
    check("left enfoca Si", m.stillIndex, 0)
    check("left reinicia 60", m.stillLeft, 60)
    check("left repinta 60 s", m.stillCount.text, "Se detendrá en 60 s")

    m.stillLeft = 18
    check("tecla up reinicia 60", Ex_StillKey("up"), true)
    check("up deja cuenta en 60", m.stillLeft, 60)
    check("up conserva foco Si", m.stillIndex, 0)

    m.stillLeft = 14
    check("tecla down reinicia 60", Ex_StillKey("down"), true)
    check("down deja cuenta en 60", m.stillLeft, 60)

    ' Tecla ajena no reinicia contador
    m.stillLeft = 22
    check("tecla options consumida", Ex_StillKey("options"), true)
    check("options no reinicia cuenta", m.stillLeft, 22)
    check("tecla play consumida", Ex_StillKey("play"), true)
    check("play no reinicia cuenta", m.stillLeft, 22)
    check("teclas ajenas no emiten evento", m.top.event, invalid)

    ' Guardia contra re-disparo de Ex_OnStill_Run mientras esta activo
    m.stillIndex = 1
    m.stillLeft = 17
    m.top.stillWatching = true
    Ex_OnStill_Run()
    check("onStill activo no pisa stillLeft", m.stillLeft, 17)
    check("onStill activo no pisa stillIndex", m.stillIndex, 1)

    ' Timeout a 0 elige No, limpia estado y no re-dispara
    m.stillLeft = 2
    m.top.event = invalid
    Ex_OnSecond_Run()
    check("en 1 sigue activo", m.stillOn, true)
    check("en 1 sin evento", m.top.event, invalid)
    Ex_OnSecond_Run()
    check("timeout apaga stillOn", m.stillOn, false)
    check("timeout cuenta en 0", m.stillLeft, 0)
    check("timeout oculta stillBox", m.stillBox.visible, false)
    check("timeout limpia stillWatching", m.top.stillWatching, false)
    check("timeout emite stillNo", m.top.event.type, "stillNo")

    m.top.event = invalid
    Ex_OnSecond_Run()
    check("tick posterior no re-emite", m.top.event, invalid)
    Ex_StillChoose(false, "timeout")
    check("choose posterior no re-emite", m.top.event, invalid)
    check("stillKey inactivo devuelve false", Ex_StillKey("OK"), false)
    check("stillKey inactivo no emite", m.top.event, invalid)

    ' onStill con flag false no abre
    m.top.stillWatching = false
    Ex_OnStill_Run()
    check("onStill flag false sigue apagado", m.stillOn, false)

    ' Eleccion Si con OK (foco inicial 0) limpia y no re-dispara
    m.top.stillWatching = true
    m.top.event = invalid
    m.stillOn = true
    m.stillIndex = 0
    m.stillLeft = 10
    m.stillBox.visible = true
    check("OK en Si consumida", Ex_StillKey("OK"), true)
    check("OK en Si emite stillYes", m.top.event.type, "stillYes")
    check("OK en Si apaga stillOn", m.stillOn, false)
    check("OK en Si limpia stillWatching", m.top.stillWatching, false)
    check("OK en Si oculta stillBox", m.stillBox.visible, false)
    m.top.event = invalid
    Ex_StillChoose(true, "ok")
    check("Si no re-dispara", m.top.event, invalid)

    ' Eleccion No con OK (foco 1) limpia y no re-dispara
    m.top.stillWatching = true
    m.top.event = invalid
    m.stillOn = true
    m.stillIndex = 1
    m.stillLeft = 10
    m.stillBox.visible = true
    check("OK en No consumida", Ex_StillKey("OK"), true)
    check("OK en No emite stillNo", m.top.event.type, "stillNo")
    check("OK en No apaga stillOn", m.stillOn, false)
    check("OK en No limpia stillWatching", m.top.stillWatching, false)
    m.top.event = invalid
    Ex_StillChoose(false, "ok")
    check("No no re-dispara", m.top.event, invalid)

    ' Tecla Back elige No, limpia y no re-dispara
    m.top.stillWatching = true
    m.top.event = invalid
    m.stillOn = true
    m.stillIndex = 0
    m.stillLeft = 15
    m.stillBox.visible = true
    check("back consumida", Ex_StillKey("back"), true)
    check("back emite stillNo", m.top.event.type, "stillNo")
    check("back apaga stillOn", m.stillOn, false)
    check("back limpia stillWatching", m.top.stillWatching, false)
    m.top.event = invalid
    Ex_StillChoose(false, "back")
    check("back no re-dispara", m.top.event, invalid)

    ' Ex_Reset limpia flag stillWatching y caja
    m.top.stillWatching = true
    m.stillOn = true
    m.stillLeft = 45
    m.stillBox.visible = true
    m.skipBtn = invalid
    m.video = invalid
    m.embTask = invalid
    m.chaptersTask = invalid
    m.syncTask = invalid
    Ex_Reset()
    check("reset apaga stillOn", m.stillOn, false)
    check("reset limpia stillLeft", m.stillLeft, 0)
    check("reset limpia stillWatching", m.top.stillWatching, false)

    finish()
end sub
