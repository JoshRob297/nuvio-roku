sub openMenu(id as string, data as object)
    m.stack.Push({ id: id, data: data, focus: 0 })
    renderMenu(0)
end sub

sub renderMenu(focus as dynamic)
    if m.stack.Count() = 0 then return
    top = m.stack.Peek()
    cfg = buildMenu(top.id, top.data)
    top.cfg = cfg
    index = ToInt(focus, 0)
    if index >= cfg.items.Count() then index = cfg.items.Count() - 1
    if index < 0 then index = 0
    top.focus = index
    m.list.config = Str_CleanDeep({
        title: cfg.title
        subtitle: Str_Of(cfg.subtitle)
        items: cfg.items
        details: cfg.details
        poster: Str_Of(cfg.poster)
        backdrop: Str_Of(cfg.backdrop)
        focus: index
    })
    if not Player_IsOpen()
        m.list.visible = true
        if m.top.dialog = invalid then m.list.setFocus(true)
    end if
end sub

sub closeMenu()
    m.stack.Pop()
    if m.stack.Count() > 0
        renderMenu(m.stack.Peek().focus)
    else
        m.list.visible = false
        if m.settingsOpen
            refreshSettings()
            focusCurrent()
            return
        end if
        if m.needsReload and not m.detailsOpen
            m.area = "page"
            showPage("home")
            return
        end if
        focusCurrent()
    end if
end sub

sub goHome()
    m.stack.Clear()
    m.list.visible = false
    m.settingsOpen = false
    m.settings.visible = false
    closeDetails(false)
    m.area = "page"
    showPage("home")
end sub

sub onListBack()
    m.lastAct = "onListBack"
    if m.busy
        cancelBusy()
        return
    end if
    if m.stack.Count() > 0
        if m.stack.Peek().id = "login"
            cancelLogin()
            return
        end if
    end if
    closeMenu()
end sub

sub onListSelected()
    m.lastAct = "onListSelected"
    if m.busy or m.stack.Count() = 0 then return
    top = m.stack.Peek()
    index = m.list.selected
    top.focus = index
    if top.cfg = invalid or index < 0 or index >= top.cfg.actions.Count() then return
    runAction(top.cfg.actions[index])
end sub

function menuOf(title as string, subtitle as string) as object
    return { title: title, subtitle: subtitle, items: [], details: [], actions: [], poster: "", backdrop: "" }
end function

sub addEntry(menu as object, label as string, detail as string, action as object)
    menu.items.Push(label)
    menu.details.Push(detail)
    menu.actions.Push(action)
end sub

function goneMenu() as object
    menu = menuOf(L("Ya no existe"), L("Este elemento cambió mientras estaba abierto."))
    addEntry(menu, L("Volver"), "", { act: "back" })
    return menu
end function

function buildMenu(id as string, data as object) as object
    if Left(id, 5) = "cloud" then return Cloud_Menu(id, data)
    if id = "settings" then return menuSettings()
    if id = "phone" then return menuPhone()
    if id = "addons" then return menuAddons()
    if id = "addon" then return menuAddon(data)
    if id = "catalogs" then return menuCatalogs()
    if id = "catalog" then return menuCatalog(data)
    if id = "profiles" then return menuProfiles()
    if id = "profile" then return menuProfile(data)
    if id = "appearance" then return menuAppearance()
    if id = "about" then return menuAbout()
    if id = "seasons" then return menuSeasons()
    if id = "episodes" then return menuEpisodes(data)
    if id = "streams" then return menuStreams()
    if id = "login" then return menuLogin()
    return goneMenu()
end function

function addonName(base as string) as string
    for each entry in m.manifests
        if entry.base = base then return entry.name
    end for
    re = CreateObject("roRegex", "^https?://([^/]+)", "i")
    found = re.Match(base)
    if found.Count() > 1 then return found[1]
    return base
end function

function menuSettings() as object
    addons = St_Addons()
    menu = menuOf(L("Ajustes"), L("Perfil: ") + St_ActiveProfile().name)
    addEntry(menu, L("Cambiar de perfil"), "", { act: "switchProfile" })
    addEntry(menu, L("Configurar desde el celular"), L("Agrega addons, colecciones, perfiles y catálogos desde el navegador de tu celular o computadora."), { go: "phone" })
    addEntry(menu, L("Addons (") + addons.Count().ToStr() + ")", L("Agrega, ordena o elimina addons."), { go: "addons" })
    addEntry(menu, L("Catálogos (") + m.catalogs.Count().ToStr() + ")", L("Muestra, oculta y reordena las filas del inicio."), { go: "catalogs" })
    addEntry(menu, L("Perfiles"), L("Crea perfiles y elige si los addons se comparten entre ellos."), { go: "profiles" })
    addEntry(menu, L("Apariencia y reproducción"), L("Color, títulos por fila, Seguir viendo y subtítulos."), { go: "appearance" })
    addEntry(menu, L("Importar colección (.json)"), L("Escribe la dirección de un archivo .json con una lista de addons."), { act: "kbCollection" })
    addEntry(menu, L("Recargar catálogos"), L("Vuelve a pedir los catálogos a todos tus addons."), { act: "reload" })
    addEntry(menu, L("Acerca de"), "", { go: "about" })
    return menu
end function

function menuPhone() as object
    url = Net_ServerUrl()
    if url = ""
        menu = menuOf(L("Configura desde tu celular"), L("El Roku no tiene conexión de red en este momento."))
        addEntry(menu, L("Volver"), "", { act: "back" })
        return menu
    end if
    subtitle = L("Conecta tu celular o computadora al mismo wifi que el Roku y abre esta dirección en el navegador (o escanea el código):")
    menu = menuOf(L("Configura desde tu celular"), subtitle)
    menu.poster = Net_QrUri(url)
    addEntry(menu, url, L("Los cambios se aplican solos. Puedes dejar esta pantalla abierta mientras configuras."), { act: "home" })
    addEntry(menu, L("Ir al inicio"), "", { act: "home" })
    return menu
end function

function menuAddons() as object
    addons = St_Addons()
    scope = L("Compartidos entre todos los perfiles")
    if not St_Settings().shared then scope = L("Solo para el perfil ") + St_ActiveProfile().name
    menu = menuOf("Addons", addons.Count().ToStr() + L(" instalados  ·  ") + scope)
    for i = 0 to addons.Count() - 1
        addEntry(menu, (i + 1).ToStr() + ".  " + addonName(addons[i]), addons[i], { go: "addon", index: i })
    end for
    addEntry(menu, L("+  Agregar addon con el teclado"), L("Escribe la dirección del addon (con o sin /manifest.json)."), { act: "kbAddon" })
    addEntry(menu, L("+  Agregar desde el celular"), L("Más cómodo: pega la dirección desde tu celular."), { go: "phone" })
    return menu
end function

function menuAddon(data as object) as object
    addons = St_Addons()
    index = ToInt(data.index, -1)
    if index < 0 or index >= addons.Count() then return goneMenu()
    menu = menuOf(addonName(addons[index]), addons[index])
    addEntry(menu, L("Subir"), L("Los addons de arriba aparecen primero."), { act: "addonMove", delta: -1 })
    addEntry(menu, L("Bajar"), "", { act: "addonMove", delta: 1 })
    addEntry(menu, L("Eliminar"), L("Quita este addon y sus catálogos."), { act: "addonRemove" })
    return menu
end function

function menuCatalogs() as object
    menu = menuOf(L("Catálogos"), L("Elige un catálogo para mostrarlo, ocultarlo o moverlo."))
    if m.catalogs.Count() = 0
        menu.subtitle = L("No hay catálogos cargados. Agrega un addon con catálogos primero.")
        addEntry(menu, L("Volver"), "", { act: "back" })
        return menu
    end if
    for each c in m.catalogs
        label = c.name + "  ·  " + TypePlural(c.kind)
        if c.hidden then label = L("Oculto  —  ") + label
        detail = L("Addon: ") + c.addon
        status = Str_Of(c.status)
        if status = "ok"
            detail = detail + "  ·  " + ToInt(c.count, 0).ToStr() + L(" títulos")
        else if status <> ""
            detail = detail + L("  ·  Problema: ") + status
        end if
        addEntry(menu, label, detail, { go: "catalog", key: c.key })
    end for
    return menu
end function

function findCatalog(key as string) as dynamic
    for each c in m.catalogs
        if c.key = key then return c
    end for
    return invalid
end function

function menuCatalog(data as object) as object
    c = findCatalog(Str_Of(data.key))
    if c = invalid then return goneMenu()
    menu = menuOf(c.name + "  ·  " + TypePlural(c.kind), L("Addon: ") + c.addon)
    if c.hidden
        addEntry(menu, L("Mostrar en el inicio"), "", { act: "catToggle" })
    else
        addEntry(menu, L("Ocultar del inicio"), "", { act: "catToggle" })
    end if
    addEntry(menu, L("Subir"), "", { act: "catMove", delta: -1 })
    addEntry(menu, L("Bajar"), "", { act: "catMove", delta: 1 })
    return menu
end function

function menuProfiles() as object
    profiles = St_Profiles()
    active = St_ActiveProfile()
    menu = menuOf(L("Perfiles"), L("Cada perfil tiene su propio Seguir viendo, color y orden de catálogos."))
    for each p in profiles
        label = p.name
        if p.id = active.id then label = label + L("   (en uso)")
        addEntry(menu, label, "", { go: "profile", id: p.id })
    end for
    addEntry(menu, L("+  Nuevo perfil"), "", { act: "kbNewProfile" })
    if St_Settings().shared
        addEntry(menu, L("Addons: compartidos entre perfiles"), L("Todos los perfiles usan la misma lista de addons. Selecciona para separarlos."), { act: "toggleShared" })
    else
        addEntry(menu, L("Addons: separados por perfil"), L("Cada perfil tiene su propia lista de addons. Selecciona para compartirlos."), { act: "toggleShared" })
    end if
    return menu
end function

function menuProfile(data as object) as object
    profiles = St_Profiles()
    idx = St_ProfileIndex(profiles, Str_Of(data.id))
    if idx < 0 then return goneMenu()
    p = profiles[idx]
    menu = menuOf(p.name, "")
    addEntry(menu, L("Usar este perfil"), "", { act: "useProfile", id: p.id })
    if profiles.Count() > 1 then addEntry(menu, L("Copiar ajustes a este perfil..."), L("Copia los ajustes de TV y reproducción de otro perfil."), { act: "copyProfile", id: p.id })
    addEntry(menu, L("Cambiar nombre"), "", { act: "kbRenameProfile" })
    addEntry(menu, L("Eliminar perfil"), L("Borra su historial y preferencias."), { act: "deleteProfile" })
    return menu
end function

function menuAppearance() as object
    prefs = St_Prefs()
    menu = menuOf(L("Apariencia y reproducción"), L("Perfil: ") + St_ActiveProfile().name)
    addEntry(menu, L("Color: ") + St_ColorName(prefs.accent), L("Selecciona para cambiar de color."), { act: "cycleColor" })
    addEntry(menu, L("Títulos por fila: ") + prefs.rowSize.ToStr(), L("Menos títulos hace que el inicio cargue más rápido."), { act: "cycleRowSize" })
    cwLabel = L("Seguir viendo: activado")
    if not prefs.continueWatching then cwLabel = L("Seguir viendo: desactivado")
    addEntry(menu, cwLabel, "", { act: "toggleCW" })
    ccLabel = L("Subtítulos: desactivados")
    if prefs.captions then ccLabel = L("Subtítulos: activados")
    addEntry(menu, ccLabel, L("Usa los subtítulos incluidos en el video cuando existen."), { act: "toggleCaptions" })
    addEntry(menu, L("Borrar historial de Seguir viendo"), "", { act: "clearHistory" })
    return menu
end function

function menuAbout() as object
    info = L("Fork no oficial de Nuvio para Roku") + chr(10) + L("Versión ") + App_Version() + L("  ·  Basado en Nuvio (licencia GPL-3.0)") + chr(10) + Device_Summary()
    menu = menuOf(L("Nuvio TV para Roku"), info)
    addEntry(menu, L("Volver"), "", { act: "back" })
    return menu
end function

function menuSeasons() as object
    menu = menuOf(m.ctx.title, m.ctx.description)
    menu.poster = m.ctx.poster
    menu.backdrop = m.ctx.background
    seasons = m.ctx.seasons
    if type(seasons) <> "roArray" or seasons.Count() = 0 then return goneMenu()
    for i = 0 to seasons.Count() - 1
        count = 0
        if type(seasons[i].episodes) = "roArray" then count = seasons[i].episodes.Count()
        addEntry(menu, Str_Of(seasons[i].label), count.ToStr() + L(" episodios"), { go: "episodes", season: i })
    end for
    return menu
end function

function menuEpisodes(data as object) as object
    seasons = m.ctx.seasons
    idx = ToInt(data.season, 0)
    if type(seasons) <> "roArray" or idx < 0 or idx >= seasons.Count() then return goneMenu()
    season = seasons[idx]
    if type(season.episodes) <> "roArray" then return goneMenu()
    menu = menuOf(m.ctx.title, season.label)
    menu.poster = m.ctx.poster
    menu.backdrop = m.ctx.background
    resumeId = ""
    for each e in St_ProgressView()
        if e.metaId = m.ctx.metaId then resumeId = e.videoId
    end for
    for each v in season.episodes
        num = ToInt(v.episode, -1)
        label = episodeTitle(v)
        if num >= 0 then label = num.ToStr() + ".  " + label
        if label = "" then label = v.id
        if v.id = resumeId then label = label + L("   (en curso)")
        detail = Str_OneLine(v.overview)
        if detail = "" then detail = Str_OneLine(v.description)
        released = Left(Str_Of(v.released), 10)
        if released <> "" then detail = released + "   " + detail
        addEntry(menu, label, detail, { act: "pickEpisode", season: idx, video: v.id })
    end for
    return menu
end function

function menuStreams() as object
    title = m.ctx.title
    if m.ctx.episodeLabel <> "" then title = title + "  ·  " + m.ctx.episodeLabel
    streams = m.ctx.streams
    menu = menuOf(title, streams.Count().ToStr() + L(" enlaces encontrados"))
    menu.poster = m.ctx.poster
    menu.backdrop = m.ctx.background
    resume = St_ResumeFor(m.ctx.videoId)
    if resume > 0
        if m.ctx.fromStart
            addEntry(menu, L("Empezar desde el principio  (cambiar)"), L("Selecciona para continuar desde ") + Fmt_Time(resume) + ".", { act: "toggleStart" })
        else
            addEntry(menu, L("Continuar desde ") + Fmt_Time(resume) + L("  (cambiar)"), L("Selecciona para empezar desde el principio."), { act: "toggleStart" })
        end if
    end if
    for i = 0 to streams.Count() - 1
        addEntry(menu, streams[i].label, streams[i].detail, { act: "play", index: i })
    end for
    return menu
end function

sub refreshMenu()
    if m.stack.Count() > 0 then renderMenu(m.stack.Peek().focus)
end sub

sub runAction(a as object)
    if IsStr(a.go)
        openMenu(a.go, a)
        return
    end if
    act = Str_Of(a.act)
    if Left(act, 5) = "cloud" and Cloud_Action(act, a) then return
    top = m.stack.Peek()
    data = top.data

    if act = "noop"
        return
    else if act = "cancelLogin"
        cancelLogin()
    else if act = "back"
        closeMenu()
    else if act = "home"
        goHome()
    else if act = "reload"
        m.needsReload = true
        goHome()
    else if act = "kbAddon"
        showKeyboard("addon", L("Dirección del addon"), "https://", {})
    else if act = "switchProfile"
        m.stack.Clear()
        m.list.visible = false
        showProfiles()
    else if act = "kbCollection"
        showKeyboard("collection", L("Dirección del .json de la colección"), "https://", {})
    else if act = "kbNewProfile"
        showKeyboard("newProfile", L("Nombre del perfil"), "", {})
    else if act = "kbRenameProfile"
        profiles = St_Profiles()
        idx = St_ProfileIndex(profiles, Str_Of(data.id))
        if idx >= 0 then showKeyboard("renameProfile", L("Nuevo nombre"), profiles[idx].name, { id: data.id })
    else if act = "addonMove"
        data.index = St_MoveAddon(ToInt(data.index, -1), ToInt(a.delta, 0))
        m.needsReload = true
        refreshMenu()
    else if act = "addonRemove"
        St_RemoveAddon(ToInt(data.index, -1))
        m.needsReload = true
        closeMenu()
    else if act = "catToggle"
        c = findCatalog(Str_Of(data.key))
        if c <> invalid
            St_SetCatalogHidden(m.catalogs, c.key, not c.hidden)
            m.server.catalogs = m.catalogs
            m.needsReload = true
        end if
        refreshMenu()
    else if act = "catMove"
        if St_MoveCatalog(m.catalogs, Str_Of(data.key), ToInt(a.delta, 0))
            m.server.catalogs = m.catalogs
            m.needsReload = true
        end if
        refreshMenu()
    else if act = "useProfile"
        St_SetActiveProfile(Str_Of(a.id))
        m.needsReload = true
        applyTheme()
        goHome()
    else if act = "copyProfile"
        ProfileCopy_Open(Str_Of(a.id))
    else if act = "deleteProfile"
        if St_DeleteProfile(Str_Of(data.id))
            m.needsReload = true
            closeMenu()
        else
            if St_NuvioLinked() and Str_Of(data.id) = "n1"
                showMessage(L("No se puede eliminar"), L("El perfil principal de tu cuenta de Nuvio no se puede eliminar."))
            else
                showMessage(L("No se puede eliminar"), L("Debe quedar al menos un perfil."))
            end if
        end if
    else if act = "toggleShared"
        St_SetShared(not St_Settings().shared)
        m.needsReload = true
        refreshMenu()
    else if act = "cycleColor"
        colors = St_Colors()
        current = 0
        for i = 0 to colors.Count() - 1
            if colors[i].hex = UCase(m.prefs.accent) then current = i
        end for
        St_SetAccent(colors[(current + 1) mod colors.Count()].hex)
        applyTheme()
        refreshMenu()
    else if act = "cycleRowSize"
        sizes = St_RowSizes()
        current = 0
        for i = 0 to sizes.Count() - 1
            if sizes[i] = m.prefs.rowSize then current = i
        end for
        St_SetRowSize(sizes[(current + 1) mod sizes.Count()])
        applyTheme()
        m.needsReload = true
        refreshMenu()
    else if act = "toggleCW"
        St_SetFlag("continueWatching", not m.prefs.continueWatching)
        applyTheme()
        refreshMenu()
    else if act = "toggleCaptions"
        St_SetFlag("captions", not m.prefs.captions)
        applyTheme()
        refreshMenu()
    else if act = "clearHistory"
        St_ClearProgress()
        showMessage(L("Listo"), L("Se borró el historial de Seguir viendo de este perfil."))
    else if act = "pickEpisode"
        season = m.ctx.seasons[ToInt(a.season, 0)]
        for each v in season.episodes
            if v.id = Str_Of(a.video) then pickEpisodeVideo(season, v)
        end for
    else if act = "toggleStart"
        m.ctx.fromStart = not m.ctx.fromStart
        refreshMenu()
    else if act = "play"
        playStream(ToInt(a.index, -1), 0)
    end if
end sub

sub handleKeyboard(kind as string, text as string, data as object)
    if Conn_Keyboard(kind, text, data) then return
    if Live_Keyboard(kind, text, data) then return
    if VodUi_Keyboard(kind, text, data) then return
    if Cloud_Keyboard(kind, text) then return
    if kind = "partyCode"
        if text.Trim() = "" then return
        Party_Join(text)
        return
    end if
    if kind = "regex"
        if text <> "" and CreateObject("roRegex", text, "i") = invalid
            showMessage(L("Patrón no válido"), L("Revisa el patrón regex. Ejemplo: 4K|2160p|Remux"))
            return
        end if
        St_SetPref("autoplayRegex", text)
        if text <> "" then St_SetPref("autoplayMode", "regex")
        refreshSettings()
        return
    end if
    if kind = "integKey"
        name = Str_Of(data.name)
        value = text.Trim()
        integ = St_Integrations()
        integ[name] = value
        if name = "tmdbKey"
            integ.tmdbEnabled = value <> "" or Key_Tmdb(integ) <> ""
            integ.tmdbFrom = "tv"
        end if
        if name = "mdbKey"
            integ["mdbEnabled"] = value <> "" or Str_Of(integ.mdbRefresh) <> "" or Str_Of(integ.mdbAccess) <> ""
            integ["mdbFrom"] = "tv"
        end if
        St_SaveIntegrations(integ)
        m.metaCache = {}
        m.needsReload = true
        refreshSettings()
        return
    end if
    if kind = "accentHex"
        if St_HexColor(text) = ""
            showMessage(L("Color no válido"), L("Escribe 6 caracteres del 0 al 9 y de la A a la F, por ejemplo FF5CA8."))
            return
        end if
        Accent_Apply(text)
        return
    end if
    if kind = "customPoster"
        St_SetPref("customPoster", text)
        m.needsReload = true
        refreshSettings()
        return
    end if
    if kind = "pickerProfile"
        if St_AddProfile(text) = invalid
            showMessage(L("No se creó"), Profile_Limit())
        end if
        showProfiles()
    else if kind = "addon"
        if St_AddAddon(text)
            m.needsReload = true
            refreshMenu()
        else
            showMessage(L("No se agregó"), L("La dirección no es válida o ese addon ya está en la lista."))
        end if
    else if kind = "collection"
        startImport(text)
    else if kind = "newProfile"
        if St_AddProfile(text) = invalid
            showMessage(L("No se creó"), L("Escribe un nombre.") + " " + Profile_Limit())
        else
            refreshMenu()
            refreshSettings()
        end if
    else if kind = "renameProfile"
        St_RenameProfile(Str_Of(data.id), text)
        applyTheme()
        refreshMenu()
    end if
end sub

function Profile_Limit() as string
    if St_NuvioLinked() then return L("Con tu cuenta de Nuvio el máximo es de 6 perfiles.")
    return L("El máximo es de 8 perfiles.")
end function


' ---- Migrado desde components/Sheet.brs (Fase 3B: consolidacion de scope MainScene) ----
sub Sheet_Open(cfg as object, handler as string, data as dynamic)
    hideExpanded()
    m.sheetHandler = handler
    m.sheetData = data
    m.sheet.config = Str_CleanDeep(cfg)
    m.sheet.visible = true
    m.sheet.setFocus(true)
end sub

sub Sheet_Close()
    m.sheet.visible = false
    m.sheet.setFocus(false)
    m.sheetHandler = ""
    focusCurrent()
end sub

sub onSheetClosed()
    m.lastAct = "onSheetClosed"
    if not m.sheet.visible then return
    if m.sheetHandler = "netDiag" then NetDiag_Cancel()
    if m.sheetHandler = "message" and Bool_Of(m.exitAfterDialog, false) then m.top.exitApp = true
    Sheet_Close()
end sub

sub onSheetChosen()
    m.lastAct = "onSheetChosen"
    if not m.sheet.visible then return
    choice = m.sheet.chosen
    handler = Str_Of(m.sheetHandler)
    data = m.sheetData
    m.sheet.visible = false
    m.sheet.setFocus(false)
    m.sheetHandler = ""
    if Conn_Sheet(handler, choice, data) then return
    if Live_Sheet(handler, choice, data) then return
    if VodUi_Sheet(handler, choice, data) then return
    if handler = "cw"
        Options_RunContinue(choice, data)
    else if handler = "poster"
        Options_RunPoster(choice, data)
    else if handler = "party"
        Party_RunMenu(choice)
    else if handler = "rateSource"
        if choice <> ""
            integ = St_Integrations()
            integ["rateSource"] = choice
            if choice = "off" then integ["rateSource"] = ""
            St_SaveIntegrations(integ)
            refreshSettings()
            Rate_Refresh(true)
        end if
        focusCurrent()
    else if handler = "moreSource"
        if choice <> ""
            St_SetPref("moreSource", choice)
            m.metaCache = {}
            refreshSettings()
        end if
        focusCurrent()
    else if handler = "rate"
        Rate_Choose(choice, data)
    else if handler = "tracking"
        if choice = "trakt" or choice = "simkl" or choice = "mdblist" then Tracking_Disconnect(choice)
        focusCurrent()
    else if handler = "langPick"
        if choice <> "" and data <> invalid
            St_SetPref(data.pref, choice)
            if data.pref = "tmdbLanguage" then m.metaCache = {}
            refreshSettings()
        end if
        focusCurrent()
    else if handler = "heroCats"
        HeroCats_Toggle(choice)
    else if handler = "accentPick"
        if choice = "custom"
            Accent_Custom()
            return
        end if
        Accent_Apply(choice)
        focusCurrent()
    else if handler = "accentCustom"
        if choice = "hex"
            showKeyboard("accentHex", L("Código del color, por ejemplo FF5CA8"), UCase(Str_Of(m.prefs.accent)), {})
            return
        end if
        Accent_Apply(choice)
        focusCurrent()
    else if handler = "uiLangPick"
        if choice <> ""
            UiLang_Apply(choice)
        else
            focusCurrent()
        end if
    else if handler = "discoverPick"
        chip = ""
        if data <> invalid then chip = Str_Of(data.chip)
        Disc_Chosen(chip, choice)
    else if handler = "message"
        if Bool_Of(m.exitAfterDialog, false) then m.top.exitApp = true
        focusCurrent()
    else if handler = "netDiag"
        if choice = "retry"
            mode = "internet"
            if type(data) = "roAssociativeArray" then mode = Str_Of(data.mode)
            NetDiag_Open(mode)
        else
            NetDiag_Cancel()
            focusCurrent()
        end if
    else if handler = "profileCopySource"
        dstId = ""
        if type(data) = "roAssociativeArray" then dstId = Str_Of(data.target)
        if choice <> "" and dstId <> ""
            ProfileCopy_Confirm(choice, dstId, false)
        else
            focusCurrent()
        end if
    else if handler = "profileCopyConfirm"
        srcId = ""
        dstId = ""
        api = false
        if type(data) = "roAssociativeArray"
            srcId = Str_Of(data.src)
            dstId = Str_Of(data.dst)
            api = Bool_Of(data.api, false)
        end if
        if choice = "api"
            ProfileCopy_Confirm(srcId, dstId, not api)
        else if choice = "apply"
            ProfileCopy_Apply(srcId, dstId, api)
        else
            focusCurrent()
        end if
    else
        focusCurrent()
    end if
end sub

function Options_FocusedItem() as dynamic
    rows = activeRows()
    if rows = invalid or not rows.isInFocusChain() then return invalid
    focus = rows.rowItemFocused
    item = getRowItem(rows, focus)
    if item = invalid then return invalid
    row = rows.content.getChild(focus[0])
    return { item: item, row: row, rows: rows, cw: Cw_IsRow(row) }
end function

function Options_Open() as boolean
    target = Options_FocusedItem()
    if target = invalid then return false
    item = target.item
    if item.itemType = "folder" and item.hasField("channelKey") and Str_Of(item.channelKey) <> "" then return Live_HomeSheet(item)
    if item.itemType = "folder" or item.itemType = "seeall" then return false
    if target.cw
        items = [{ id: "details", label: L("Ir a detalles") }]
        if Str_Of(St_Pref("autoplayMode")) <> "manual" or Bool_Of(St_Pref("reuseLink"), false) then items.Push({ id: "manual", label: L("Reproducir manualmente") })
        items.Push({ id: "restart", label: L("Empezar desde el principio") })
        items.Push({ id: "watched", label: L("Marcar como visto") })
        items.Push({ id: "remove", label: L("Eliminar") })
        Sheet_Open({ title: item.title, subtitle: L("Elige qué hacer con este elemento."), items: items, style: "tv" }, "cw", target)
        return true
    end if
    items = [{ id: "details", label: L("Ir a detalles") }]
    if St_InLibrary(item.metaId)
        items.Push({ id: "library", label: L("Eliminar de biblioteca") })
    else
        items.Push({ id: "library", label: L("Añadir a biblioteca") })
    end if
    kind = LCase(item.itemType)
    if kind = "movie" or kind = "series" or kind = "tv"
        if St_IsWatched(item.metaId)
            items.Push({ id: "watched", label: L("Marcar como no visto") })
        else
            items.Push({ id: "watched", label: L("Marcar como visto") })
        end if
    end if
    if Left(Str_Of(item.metaId), 4) = "iptv" then items.Push({ id: "fixmatch", label: L("Corregir coincidencia") })
    Sheet_Open({ title: item.title, subtitle: L("Acciones del título"), items: items, style: "tv" }, "poster", target)
    return true
end function

sub Options_RunContinue(choice as string, target as object)
    item = target.item
    if choice = "details"
        openDetails(item)
    else if choice = "manual"
        openDetails(item)
        m.details.visible = false
        m.ctx.direct = true
        m.ctx.forceManual = true
        runDetailAction("play")
    else if choice = "restart"
        openDetails(item)
        m.details.visible = false
        m.ctx.direct = true
        m.ctx.restartSame = true
        runDetailAction("restart")
    else if choice = "watched"
        Cw_MarkWatched(item)
    else if choice = "remove"
        St_RemoveProgress(item.metaId)
        refreshContinueRow()
        if m.page = "library" then buildLibrary()
        focusCurrent()
    else
        focusCurrent()
    end if
end sub

sub Options_RunPoster(choice as string, target as object)
    pt = CreateObject("roTimespan")
    m.lastAct = "Options_RunPoster"
    Options_RunPoster_Run(choice, target)
    Perf_Log("Options_RunPoster", pt)
end sub

sub Options_RunPoster_Run(choice as string, target as object)
    item = target.item
    if choice = "details"
        openDetails(item)
        return
    end if
    if choice = "fixmatch"
        VodUi_FixStart(item)
        return
    end if
    if choice = "library"
        poster = Details_Poster(item)
        added = St_ToggleLibrary({ id: item.metaId, kind: item.itemType, name: item.title, poster: poster })
        if added then Toast_Show(L("Agregado a Mi lista.")) else Toast_Show(L("Quitado de Mi lista."))
        if m.page = "library" then buildLibrary()
    else if choice = "watched"
        Watched_Toggle(item)
    end if
    focusCurrent()
end sub

sub Cw_MarkWatched(item as object)
    kind = LCase(item.itemType)
    if kind = "tv" then kind = "series"
    s = -1
    e = -1
    if item.hasField("cwSeason") then s = item.cwSeason
    if item.hasField("cwEpisode") then e = item.cwEpisode
    if s < 0 or e <= 0
        found = CreateObject("roRegex", ":(\d+):(\d+)$", "").Match(Str_Of(item.videoId))
        if found.Count() > 2
            s = found[1].ToInt()
            e = found[2].ToInt()
        end if
    end if
    entry = { id: item.metaId, kind: kind, title: item.title, season: invalid, episode: invalid }
    if kind = "series" and s >= 0 and e > 0
        entry.season = s
        entry.episode = e
    end if
    St_SetWatched([entry], true)
    St_RemoveProgress(item.metaId)
    refreshContinueRow()
    if m.page = "library" then buildLibrary()
    Toast_Show(L("Marcado como visto."))
    focusCurrent()
end sub

sub Watched_Toggle(item as object)
    id = item.metaId
    watched = not St_IsWatched(id)
    kind = LCase(item.itemType)
    if kind = "tv" then kind = "series"
    entries = [{ id: id, kind: kind, title: item.title, season: invalid, episode: invalid }]
    if kind = "series"
        meta = m.metaCache[id]
        if meta <> invalid and type(meta.videos) = "roArray"
            for each v in meta.videos
                if type(v) = "roAssociativeArray" and ToInt(v.season, 0) > 0 and ToInt(v.episode, 0) > 0
                    entries.Push({ id: id, kind: kind, title: item.title, season: ToInt(v.season, 0), episode: ToInt(v.episode, 0) })
                end if
            end for
        end if
    end if
    St_SetWatched(entries, watched)
    if watched
        St_RemoveProgress(id)
        refreshContinueRow()
        Toast_Show(L("Marcado como visto."))
    else
        Toast_Show(L("Marcado como no visto."))
    end if
    Watched_Refresh(id, watched)
end sub

sub Watched_Refresh(id as string, watched as boolean)
    for each rows in [m.homeRows, m.libraryRows, m.searchRows]
        root = rows.content
        if root <> invalid
            for i = 0 to root.getChildCount() - 1
                row = root.getChild(i)
                for j = 0 to row.getChildCount() - 1
                    it = row.getChild(j)
                    if it.hasField("metaId") and it.metaId = id and it.hasField("watched") then it.watched = watched
                end for
            end for
        end if
    end for
end sub


' ---- Migrado desde components/Party.brs (Fase 3B: consolidacion de scope MainScene) ----
sub Party_Start()
    if m.partyTask <> invalid then return
    m.partyTask = CreateObject("roSGNode", "PartyTask")
    m.partyTask.observeField("result", "onPartyState")
    m.partyTask.control = "RUN"
end sub

sub Party_Send(cmd as object)
    Party_Start()
    m.partyCmdId = ToInt(m.partyCmdId, 0) + 1
    cmd.id = m.partyCmdId
    m.partyTask.command = cmd
end sub

function Party_Type(kind as string) as string
    k = LCase(kind)
    if k = "movie" then return "movie"
    if k = "tv" or k = "show" then return "series"
    return k
end function

function Party_Key(kind as string, metaId as string, season as dynamic, episode as dynamic) as string
    s = ""
    e = ""
    if season <> invalid and ToInt(season, -1) >= 0 then s = ToInt(season, -1).ToStr()
    if episode <> invalid and ToInt(episode, -1) > 0 then e = ToInt(episode, -1).ToStr()
    return LCase(Party_Type(kind)) + "|" + metaId + "|" + s + "|" + e
end function

function Party_MediaKey(media as dynamic) as string
    if type(media) <> "roAssociativeArray" then return ""
    return Party_Key(Str_Of(media.meta_type), Str_Of(media.meta_id), media.season, media.episode)
end function

function Party_PlayingKey() as string
    if not Player_IsOpen() or m.ctx = invalid then return ""
    return Party_Key(Str_Of(m.ctx.kind), Str_Of(m.ctx.metaId), m.ctx.epSeason, m.ctx.epEpisode)
end function

function Party_CanControl() as boolean
    if m.party = invalid then return false
    if not Bool_Of(m.party.hostOnly, false) then return true
    return Str_Of(m.party.hostId) = Str_Of(m.party.memberId)
end function

function Party_IsHost() as boolean
    if m.party = invalid then return false
    return Str_Of(m.party.hostId) <> "" and Str_Of(m.party.hostId) = Str_Of(m.party.memberId)
end function

function Party_Media() as object
    kind = Party_Type(Str_Of(m.ctx.kind))
    media = { type: kind, meta_id: m.ctx.metaId, meta_type: kind, video_id: m.ctx.videoId, season: invalid, episode: invalid, title: Str_Of(m.ctx.title), episode_title: invalid, description: invalid, poster: invalid, background: invalid, logo: invalid }
    s = ToInt(m.ctx.epSeason, -1)
    e = ToInt(m.ctx.epEpisode, -1)
    if s >= 0 and e > 0
        media.season = s
        media.episode = e
    end if
    if m.ctx.episodeMeta <> invalid and m.ctx.episodeLabel <> "" and Str_Of(m.ctx.episodeMeta.name) <> "" then media.episode_title = m.ctx.episodeMeta.name
    if Str_Of(m.ctx.description) <> "" then media.description = Left(m.ctx.description, 600)
    if Str_Of(m.ctx.poster) <> "" then media.poster = m.ctx.poster
    if Str_Of(m.ctx.background) <> "" then media.background = m.ctx.background
    if Str_Of(m.ctx.logo) <> "" then media.logo = m.ctx.logo
    st = m.ctx.playingStream
    if type(st) = "roAssociativeArray"
        source = { name: invalid, filename: invalid, binge_group: invalid, addon_id: invalid }
        if Str_Of(st.name) <> "" then source.name = Left(Str_OneLine(st.name), 120)
        if Str_Of(st.filename) <> "" then source.filename = st.filename
        if Str_Of(st.binge) <> "" then source.binge_group = st.binge
        if Str_Of(st.addon) <> "" then source.addon_id = st.addon
        media.source = source
    end if
    return media
end function

function Party_Playback(paused as boolean, positionSec as float) as object
    seq = 0
    if m.party <> invalid and type(m.party.playback) = "roAssociativeArray" then seq = ToInt(m.party.playback.seq, 0)
    if ToInt(m.partyMySeq, 0) > seq then seq = ToInt(m.partyMySeq, 0)
    seq = seq + 1
    m.partyMySeq = seq
    member = invalid
    if m.party <> invalid and Str_Of(m.party.memberId) <> "" then member = m.party.memberId
    ms = Int(positionSec * 1000)
    if ms < 0 then ms = 0
    return { seq: seq, member_id: member, paused: paused, position_ms: ms, rate: 1, at: 0, media_key: Party_PlayingKey(), waiting: false }
end function

sub Party_Create()
    if not Player_IsOpen() then return
    m.partyPending = "create"
    m.partyMySeq = 0
    paused = m.playerVideo.state = "paused"
    Party_Send({ action: "create", media: Party_Media(), playback: Party_Playback(paused, m.playerVideo.position) })
end sub

sub Party_Join(code as string)
    clean = UCase(code.Trim()).Replace(" ", "")
    if clean = "" then return
    m.partyPending = "join"
    m.partyMySeq = 0
    m.partyIdle = ""
    m.partyFollowing = ""
    if m.partyJoin.visible
        m.partyJoin.busy = true
        m.partyJoin.status = ""
    else
        showBusy(L("Uniéndote a la Watch Party..."))
    end if
    Party_Send({ action: "join", code: clean })
end sub

sub Party_Leave()
    if m.party = invalid then return
    if Party_IsHost() then Party_Send({ action: "end" }) else Party_Send({ action: "leave" })
end sub

function Party_ErrorText(code as string) as string
    if code = "party_not_found" then return L("No se encontró ninguna Watch Party con ese código.")
    if code = "party_full" then return L("Esta Watch Party está llena.")
    if code = "party_ended" then return L("Esta Watch Party ha terminado.")
    if code = "not_member" or code = "removed" then return L("No puedes unirte a esta Watch Party.")
    if code = "rate_limited" then return L("Demasiados intentos. Vuelve a intentarlo en unos minutos.")
    if code = "network" then return L("No se pudo conectar con la Watch Party. Revisa tu conexión.")
    return L("Las Watch Parties no están disponibles en este momento.")
end function

sub Party_JoinFailed(text as string)
    if m.partyJoin.visible
        m.partyJoin.busy = false
        m.partyJoin.status = text
    else
        hideBusy()
        showMessage("Watch Party", text)
    end if
end sub

sub onPartyState()
    m.lastAct = "onPartyState"
    st = m.partyTask.result
    if st = invalid then return
    kind = Str_Of(st.type)
    pending = Str_Of(m.partyPending)
    if kind = "left"
        m.partyLastStatus = ""
        m.party = invalid
        m.partyPending = ""
        Party_Indicator()
        Party_PanelRefresh()
        return
    end if
    if kind = "error"
        if pending = "join"
            m.partyPending = ""
            Party_JoinFailed(Party_ErrorText("network"))
        else if pending <> ""
            m.partyPending = ""
            m.partyStarting = false
            Party_PanelRefresh()
            Toast_Show(Party_ErrorText("network"))
        end if
        return
    end if
    if kind <> "snapshot" then return
    snap = st.snap
    p = snap.party
    if IsStr(snap.error) or type(p) <> "roAssociativeArray"
        hadParty = m.party <> invalid
        m.party = invalid
        m.partyPending = ""
        m.partyStarting = false
        Party_Indicator()
        Party_PanelRefresh()
        code = "party_ended"
        if IsStr(snap.error) then code = snap.error
        if pending = "join"
            Party_JoinFailed(Party_ErrorText(code))
        else if hadParty and code = "party_ended"
            Toast_Show(L("La Watch Party ha terminado"))
        else if hadParty or pending <> ""
            hideBusy()
            Toast_Show(Party_ErrorText(code))
        end if
        return
    end if
    member = Str_Of(snap.member_id)
    if member = "" and m.party <> invalid then member = Str_Of(m.party.memberId)
    previous = m.party
    if previous = invalid or previous.id <> Str_Of(p.id) then m.partyLastStatus = ""
    maxMembers = 8
    if p.max_members <> invalid then maxMembers = ToInt(p.max_members, 8)
    m.party = { id: Str_Of(p.id), code: Str_Of(p.code), hostId: Str_Of(p.host_member_id), hostOnly: Bool_Of(p.host_only, false), media: p.media, playback: p.playback, members: snap.members, memberId: member, serverNow: st.serverNow, mediaKey: Party_MediaKey(p.media), maxMembers: maxMembers }
    if type(m.party.members) <> "roArray" then m.party.members = []
    m.partyStamp = CreateObject("roTimespan")
    m.partyPending = ""
    m.partyStarting = false
    Party_Indicator()
    if previous <> invalid and previous.id = m.party.id then Party_Notices(previous, m.party)
    if pending = "join"
        hideBusy()
        if m.partyJoin.visible
            m.partyJoin.busy = false
            m.partyJoin.visible = false
        end if
        Toast_Show(L("Ya estás dentro"))
    end if
    Party_PanelRefresh()
    if Str_Of(m.partyLastStatus) = ""
        if Player_IsOpen() and (m.playerVideo.state = "playing" or m.playerVideo.state = "paused") then Party_Status("ready") else Party_Status("browsing")
    end if
    Party_Follow()
end sub

sub Party_Indicator()
    if m.party = invalid
        if m.player <> invalid then m.player.partyText = ""
        return
    end if
    if m.player = invalid then return
    text = "Watch Party · " + m.party.code + " · " + m.party.members.Count().ToStr()
    if m.party.members.Count() = 1 then text = text + L(" persona") else text = text + L(" personas")
    m.player.partyText = text
end sub

sub Party_Follow()
    if m.party = invalid then return
    key = m.party.mediaKey
    if key = "" then return
    if key = Party_PlayingKey()
        m.partyFollowing = ""
        Party_Sync()
        return
    end if
    if m.partyQuiet <> invalid and m.partyQuiet.TotalMilliseconds() < 3000 then return
    if Str_Of(m.partyFollowing) = key or Str_Of(m.partyIdle) = key then return
    Party_Open(m.party.media)
end sub

sub Party_Open(media as object)
    key = Party_MediaKey(media)
    if Player_IsOpen() then closePlayer(true)
    m.partyFollowing = key
    m.partyIdle = ""
    if m.streamsOpen then closeStreams(false)
    m.stack.Clear()
    m.list.visible = false
    if m.settingsOpen then closeSettings()
    holder = CreateObject("roSGNode", "ContentNode")
    item = Content_Item(holder, {
        title: Str_Of(media.title)
        poster: Str_Of(media.poster)
        description: Str_Of(media.description)
        kind: Str_Of(media.meta_type)
        metaId: Str_Of(media.meta_id)
        videoId: ""
        background: Str_Of(media.background)
        logo: Str_Of(media.logo)
        metaLine: ""
        episodeLabel: ""
        progress: 0.0
    })
    openDetails(item)
    m.ctx.partyMedia = media
    m.ctx.nextAuto = true
    m.ctx.fromStart = true
    src = media.source
    if type(src) = "roAssociativeArray"
        m.ctx.bingePrefer = Str_Of(src.binge_group)
        m.ctx.partyFile = Str_Of(src.filename)
    end if
    runDetailAction("partyPlay")
end sub

sub Party_PlayMedia()
    media = m.ctx.partyMedia
    if type(media) <> "roAssociativeArray"
        playMain()
        return
    end if
    s = ToInt(media.season, -1)
    e = ToInt(media.episode, -1)
    if isSeries() and s >= 0 and e > 0
        for each season in m.ctx.seasons
            for each v in season.episodes
                if ToInt(v.season, -1) = s and ToInt(v.episode, -1) = e
                    pickEpisodeVideo(season, v)
                    return
                end if
            end for
        end for
        if Str_Of(media.video_id) <> ""
            pickEpisodeById(media.video_id)
            return
        end if
    end if
    playMain()
end sub

sub Party_Sync()
    if m.party = invalid or not Player_IsOpen() then return
    pb = m.party.playback
    if type(pb) <> "roAssociativeArray" then return
    if Str_Of(pb.media_key) <> "" and Str_Of(pb.media_key) <> m.party.mediaKey then return
    if Str_Of(pb.member_id) = Str_Of(m.party.memberId) and ToInt(pb.seq, 0) <= ToInt(m.partyMySeq, 0) then return
    if m.partyQuiet <> invalid and m.partyQuiet.TotalMilliseconds() < 3000 then return
    state = m.playerVideo.state
    if state <> "playing" and state <> "paused" then return
    paused = Bool_Of(pb.paused, false)
    expected = 0& + pb.position_ms
    if not paused
        now = 0& + m.party.serverNow
        if m.partyStamp <> invalid then now = now + m.partyStamp.TotalMilliseconds()
        elapsed = now - pb.at
        if elapsed > 0 then expected = expected + elapsed
    end if
    total = m.playerVideo.duration * 1000
    if total > 0 and expected > total then expected = total
    local = Int(m.playerVideo.position * 1000)
    drift = local - expected
    if drift < 0 then drift = -drift
    tolerance = 1500
    if paused then tolerance = 500
    if drift > tolerance then m.playerVideo.seek = expected / 1000
    if paused and state = "playing" then m.playerVideo.control = "pause"
    if not paused and state = "paused" then m.playerVideo.control = "resume"
end sub

sub Party_Publish(paused as boolean, positionSec as float)
    if m.party = invalid then return
    if not Party_CanControl()
        Party_Sync()
        return
    end if
    m.partyQuiet = CreateObject("roTimespan")
    Party_Send({ action: "update", playback: Party_Playback(paused, positionSec) })
end sub

sub Party_OnPlaying()
    if m.party = invalid or m.playerVideo = invalid then return
    m.partyIdle = ""
    key = Party_PlayingKey()
    if key = m.party.mediaKey
        m.partyFollowing = ""
        Party_Sync()
        return
    end if
    if Str_Of(m.partyFollowing) <> "" then return
    if not Party_IsHost() then return
    m.partyQuiet = CreateObject("roTimespan")
    Party_Send({ action: "update", media: Party_Media(), playback: Party_Playback(m.playerVideo.state = "paused", m.playerVideo.position) })
end sub

sub Party_Status(status as string)
    if m.party = invalid then return
    key = Party_PlayingKey()
    if status = "browsing" then key = ""
    stamp = status + "|" + key
    if Str_Of(m.partyLastStatus) = stamp then return
    m.partyLastStatus = stamp
    media = invalid
    if key <> "" then media = key
    Party_Send({ action: "status", status: status, mediaKey: media })
end sub

sub Party_OnVideoState(state as string)
    if m.party = invalid then return
    if state = "buffering"
        if Str_Of(m.partyLastStatus) = "" or Left(Str_Of(m.partyLastStatus), 8) = "browsing" then Party_Status("loading") else Party_Status("buffering")
    else if state = "playing" or state = "paused"
        Party_Status("ready")
    end if
end sub

sub Party_Menu()
    m.partyPanelMode = "auto"
    m.partyPanel.visible = true
    Party_PanelRefresh()
    m.partyPanel.setFocus(true)
end sub

function Party_MemberName(id as string) as string
    if m.party = invalid then return ""
    for each mem in m.party.members
        if type(mem) = "roAssociativeArray" and Str_Of(mem.member_id) = id then return Str_Of(mem.display_name)
    end for
    return ""
end function

sub Party_Notices(before as object, after as object)
    names = {}
    for each mem in before.members
        if type(mem) = "roAssociativeArray" then names[Str_Of(mem.member_id)] = Str_Of(mem.display_name)
    end for
    now = {}
    for each mem in after.members
        if type(mem) = "roAssociativeArray"
            id = Str_Of(mem.member_id)
            now[id] = true
            if not names.DoesExist(id) and id <> after.memberId then Toast_Show(L("{n} se unió a la Watch Party").Replace("{n}", Str_Of(mem.display_name)))
        end if
    end for
    for each id in names
        if not now.DoesExist(id) and id <> after.memberId then Toast_Show(L("{n} salió de la Watch Party").Replace("{n}", names[id]))
    end for
    a = before.playback
    b = after.playback
    if type(a) <> "roAssociativeArray" or type(b) <> "roAssociativeArray" then return
    if ToInt(b.seq, 0) <= ToInt(a.seq, 0) then return
    who = Str_Of(b.member_id)
    if who = "" or who = after.memberId then return
    name = Party_MemberName(who)
    if name = "" then return
    if Bool_Of(b.paused, false) and not Bool_Of(a.paused, false)
        Toast_Show(L("{n} pausó").Replace("{n}", name))
    else if not Bool_Of(b.paused, false) and Bool_Of(a.paused, false)
        Toast_Show(L("{n} reanudó").Replace("{n}", name))
    else
        diff = (0& + b.position_ms) - a.position_ms
        if diff < 0 then diff = -diff
        if diff > 8000
            secs = Int((0& + b.position_ms) / 1000)
            Toast_Show(L("{n} saltó a {t}").Replace("{n}", name).Replace("{t}", Fmt_Time(secs)))
        end if
    end if
end sub

sub Party_PanelRefresh()
    if not m.partyPanel.visible then return
    profile = St_ActiveProfile()
    color = St_ProfileColor(St_ActiveProfileIndex())
    st = { profileName: Str_Of(profile.name), profileColor: color, profileAvatar: Str_Of(profile.avatar), signedIn: St_Integrations().nuvioAccess <> "" }
    if m.party = invalid
        st.mode = "start"
        if Bool_Of(m.partyStarting, false) then st.signedIn = St_Integrations().nuvioAccess <> ""
    else
        st.mode = "party"
        if m.partyPanelMode = "invite" then st.mode = "invite"
        st.code = m.party.code
        st.isHost = Party_IsHost()
        st.hostOnly = m.party.hostOnly
        st.maxMembers = m.party.maxMembers
        st.inviteLink = "https://nuvio.tv/party/" + m.party.code
        media = m.party.media
        if type(media) = "roAssociativeArray"
            st.mediaTitle = Str_Of(media.title)
            seNum = ToInt(media.season, -1)
            epNum = ToInt(media.episode, -1)
            if seNum >= 0 and epNum > 0
                ep = L("T{s} E{e}").Replace("{s}", seNum.ToStr()).Replace("{e}", epNum.ToStr())
                if Str_Of(media.episode_title) <> "" then ep = ep + "  ·  " + Str_Of(media.episode_title)
                st.episode = ep
            end if
        end if
        list = []
        for each mem in m.party.members
            if type(mem) = "roAssociativeArray"
                id = Str_Of(mem.member_id)
                you = id = m.party.memberId
                status = L("Viendo")
                list.Push({ name: Str_Of(mem.display_name), color: Str_Of(mem.avatar_color), avatar: Str_Of(mem.avatar_url), host: id = m.party.hostId, you: you, status: status })
            end if
        end for
        st.members = list
    end if
    m.partyPanel.accent = m.accent
    m.partyPanel.state = st
end sub

sub Party_PanelClose()
    m.partyPanel.visible = false
    m.partyPanelMode = "auto"
    focusCurrent()
end sub

sub onPartyPanelEvent()
    m.lastAct = "onPartyPanelEvent"
    ev = m.partyPanel.event
    if ev = invalid then return
    kind = Str_Of(ev.type)
    if kind = "close"
        Party_PanelClose()
    else if kind = "start"
        if m.party = invalid and not Bool_Of(m.partyStarting, false)
            m.partyStarting = true
            Party_Create()
        end if
    else if kind = "invite"
        m.partyPanelMode = "invite"
        Party_PanelRefresh()
    else if kind = "inviteBack"
        m.partyPanelMode = "auto"
        Party_PanelRefresh()
    else if kind = "hostOnly" and m.party <> invalid
        m.party.hostOnly = not m.party.hostOnly
        Party_PanelRefresh()
        Party_Send({ action: "hostOnly", value: m.party.hostOnly })
    else if kind = "leave"
        Party_Send({ action: "leave" })
        Party_PanelClose()
    else if kind = "end"
        items = [{ id: "cancel", label: L("Cancelar") }, { id: "end", label: L("Terminar para todos"), danger: true }]
        Sheet_Open({ title: L("¿Terminar la Watch Party?"), subtitle: L("Todos se desconectarán de la party."), items: items }, "party", invalid)
    end if
end sub

sub Party_RunMenu(choice as string)
    if choice = "end" and m.party <> invalid
        Party_Send({ action: "end" })
        Party_PanelClose()
        return
    end if
    focusCurrent()
end sub

sub PartyJoin_Open()
    if St_Integrations().nuvioAccess = ""
        showMessage("Watch Party", L("Inicia sesión en tu cuenta de Nuvio para usar las Watch Parties."))
        return
    end if
    profile = St_ActiveProfile()
    m.partyJoin.profile = { name: Str_Of(profile.name), color: St_ProfileColor(St_ActiveProfileIndex()), avatar: Str_Of(profile.avatar) }
    m.partyJoin.reset = true
    m.partyJoin.busy = false
    m.partyJoin.visible = true
    m.partyJoin.setFocus(true)
end sub

sub onPartyJoinEvent()
    m.lastAct = "onPartyJoinEvent"
    ev = m.partyJoin.event
    if ev = invalid then return
    if Str_Of(ev.type) = "join"
        Party_Join(Str_Of(ev.code))
    else if Str_Of(ev.type) = "back"
        m.partyJoin.visible = false
        focusCurrent()
    end if
end sub


' ---- Migrado desde components/VodUi.brs (Fase 3B: consolidacion de scope MainScene) ----
sub VodUi_FixStart(item as object)
    kind = LCase(Str_Of(item.itemType))
    if kind = "tv" then kind = "series"
    showKeyboard("vodFix", L("Escribe el nombre como aparece en TMDB (puedes agregar el año). Déjalo vacío para volver a automático."), Str_Of(item.title), { ref: Str_Of(item.metaId), kind: kind, title: Str_Of(item.title) })
end sub

function VodUi_Keyboard(kind as string, text as string, data as dynamic) as boolean
    if kind <> "vodFix" then return false
    if type(data) <> "roAssociativeArray" then return true
    if text.Trim() = ""
        VodUi_Run("vodFix", { ref: Str_Of(data.ref), id: "" }, data)
        return true
    end if
    showBusy(L("Buscando..."))
    VodUi_Run("vodCandidates", { query: text.Trim(), kind: Str_Of(data.kind) }, data)
    return true
end function

sub VodUi_Run(mode as string, params as object, data as object)
    task = CreateObject("roSGNode", "IptvTask")
    task.mode = mode
    task.params = params
    task.observeField("result", "onVodUiResult")
    task.control = "RUN"
    m.vodUiTask = task
    m.vodUiData = data
end sub

sub onVodUiResult(event as object)
    m.lastAct = "onVodUiResult"
    task = event.getRoSGNode()
    if m.vodUiTask = invalid or not task.isSameNode(m.vodUiTask) then return
    m.vodUiTask = invalid
    hideBusy()
    r = task.result
    data = m.vodUiData
    if type(r) <> "roAssociativeArray" or type(data) <> "roAssociativeArray" then return
    if r.mode = "vodCandidates"
        items = []
        if type(r.list) = "roArray"
            for each c in r.list
                label = Str_Of(c.name)
                if Str_Of(c.year) <> "" then label = label + "  (" + Str_Of(c.year) + ")"
                items.Push({ id: Str_Of(c.id), label: label })
            end for
        end if
        if items.Count() = 0
            showMessage(L("Corregir coincidencia"), L("No se encontró ningún título con ese nombre."))
            return
        end if
        items.Push({ id: "auto", label: L("Volver a automático") })
        Sheet_Open({ title: L("Corregir coincidencia"), subtitle: Str_Of(data.title), items: items, style: "tv" }, "vodFix", data)
    else if r.mode = "vodFix"
        ref = Str_Of(data.ref)
        if m.metaCache <> invalid and m.metaCache.DoesExist(ref) then m.metaCache.Delete(ref)
        if Str_Of(r.id) = "" then Toast_Show(L("Volvió a la coincidencia automática.")) else Toast_Show(L("Listo. Desde ahora se usará ese título."))
        focusCurrent()
    end if
end sub

function VodUi_Sheet(handler as string, choice as string, data as dynamic) as boolean
    if handler <> "vodFix" then return false
    if choice = "" or type(data) <> "roAssociativeArray"
        focusCurrent()
        return true
    end if
    id = choice
    if id = "auto" then id = ""
    VodUi_Run("vodFix", { ref: Str_Of(data.ref), id: id }, data)
    return true
end function


' ---- Migrado desde components/RatingsUi.brs (Fase 3B: consolidacion de scope MainScene) ----
sub Rate_Refresh(force as boolean)
    if Rate_Source(St_Integrations()) = "" then return
    if m.rateLoadTask <> invalid then return
    m.rateLoadTask = CreateObject("roSGNode", "AccountTask")
    m.rateLoadTask.mode = "rateLoad"
    m.rateLoadTask.params = { force: force }
    m.rateLoadTask.observeField("result", "onRateLoaded")
    m.rateLoadTask.control = "RUN"
end sub

sub onRateLoaded(event as object)
    m.lastAct = "onRateLoaded"
    task = event.getRoSGNode()
    if m.rateLoadTask = invalid or not task.isSameNode(m.rateLoadTask) then return
    m.rateLoadTask = invalid
    r = task.result
    if r = invalid or not Bool_Of(r.changed, false) then return
    Rate_Repaint()
end sub

sub Rate_Repaint()
    if not m.detailsOpen or m.ctx = invalid then return
    renderDetailButtons()
    if m.ctx.meta <> invalid
        Details_Extra()
        ex = m.details.extra
        ex.keep = true
        m.details.extra = ex
    end if
end sub

sub Rate_Open(kind as string, metaId as string, season as integer, episode as integer, title as string)
    source = Rate_Source(St_Integrations())
    if source = "" then return
    mine = Rate_Get(kind, metaId, season, episode)
    extra = ""
    name = title
    cut = Instr(1, title, "  ·  ")
    if cut > 0
        name = Left(title, cut - 1)
        extra = Mid(title, cut + 5)
    end if
    m.rateData = { kind: kind, metaId: metaId, season: season, episode: episode }
    m.rateFocus = invalid
    m.ratePanel.data = { kicker: L("Tu calificación"), title: name, subtitle: extra, value: mine, provider: Rate_Name(source) }
    m.ratePanel.visible = true
    m.ratePanel.setFocus(true)
end sub

sub onRatePanel()
    m.lastAct = "onRatePanel"
    r = m.ratePanel.result
    m.ratePanel.visible = false
    data = m.rateData
    if type(r) <> "roAssociativeArray" or type(data) <> "roAssociativeArray" or r.action = "cancel"
        focusCurrent()
        return
    end if
    rating = ToInt(r.value, 0)
    if r.action = "remove" then rating = 0
    Rate_Choose(rating.ToStr(), data)
end sub

sub Rate_Choose(choice as string, data as dynamic)
    if choice = "" or type(data) <> "roAssociativeArray"
        focusCurrent()
        return
    end if
    rating = choice.ToInt()
    params = { kind: data.kind, metaId: data.metaId, season: data.season, episode: data.episode, rating: rating }
    m.rateTask = CreateObject("roSGNode", "AccountTask")
    m.rateTask.mode = "rateSend"
    m.rateTask.params = params
    m.rateTask.observeField("result", "onRateSent")
    m.rateTask.control = "RUN"
    focusCurrent()
end sub

sub onRateSent(event as object)
    m.lastAct = "onRateSent"
    task = event.getRoSGNode()
    if m.rateTask = invalid or not task.isSameNode(m.rateTask) then return
    m.rateTask = invalid
    r = task.result
    if r = invalid then r = {}
    if not Bool_Of(r.ok, false)
        Toast_Show(Str_Of(r.error))
        return
    end if
    if ToInt(r.rating, 0) > 0 then Toast_Show(L("Calificación guardada.")) else Toast_Show(L("Calificación quitada."))
    Rate_Repaint()
end sub


' ---- Migrado desde components/CloudUi.brs (Fase 3B: consolidacion de scope MainScene) ----
function Cloud_On() as boolean
    integ = St_Integrations()
    return Bool_Of(integ.cloudOn, true) and Cloud_Connected(integ).Count() > 0
end function

sub Cloud_LibraryRow(root as object)
    if not Cloud_On() then return
    row = root.createChild("ContentNode")
    row.title = L("Biblioteca en la nube")
    names = []
    for each acc in Cloud_Connected(St_Integrations())
        names.Push(acc.name)
    end for
    Content_Item(row, {
        title: L("Tu nube")
        poster: "pkg:/images/cloud_library.png"
        kind: "folder"
        metaId: "cloud:all"
        metaLine: names.Join("  ·  ")
        description: L("Explora y reproduce lo que ya tienes en tus cuentas conectadas.")
    })
end sub

function Cloud_IsItem(item as dynamic) as boolean
    if item = invalid or not item.hasField("metaId") then return false
    return Left(Str_Of(item.metaId), 6) = "cloud:"
end function

sub Cloud_Open()
    if m.cloudFilter = invalid then m.cloudFilter = { provider: "", type: "", query: "" }
    Cloud_Run({ mode: "list" }, L("Abriendo tu nube..."))
end sub

sub Cloud_Run(params as object, busyText as string)
    showBusy(busyText)
    m.cloudTask = CreateObject("roSGNode", "CloudTask")
    m.cloudTask.params = params
    m.cloudTask.observeField("result", "onCloudDone")
    m.cloudTask.control = "RUN"
end sub

sub onCloudDone(event as object)
    m.lastAct = "onCloudDone"
    task = event.getRoSGNode()
    if m.cloudTask = invalid or not task.isSameNode(m.cloudTask) then return
    m.cloudTask = invalid
    hideBusy()
    r = task.result
    if r = invalid then r = {}
    if not Bool_Of(r.ok, false)
        showMessage(L("Biblioteca en la nube"), Str_Of(r.error))
        return
    end if
    mode = Str_Of(r.mode)
    if mode = "list"
        m.cloud = { items: r.items, providers: r.providers, errors: r.errors }
        if m.stack.Count() > 0 and m.stack.Peek().id = "cloud"
            renderMenu(m.stack.Peek().focus)
        else
            openMenu("cloud", {})
        end if
    else if mode = "files"
        index = ToInt(r.index, -1)
        if m.cloud = invalid or index < 0 or index >= m.cloud.items.Count() then return
        m.cloud.items[index].files = r.files
        Cloud_PickItem(index)
    end if
end sub

function Cloud_TypeName(kind as string) as string
    if kind = "torrent" then return L("Torrents")
    if kind = "usenet" then return L("Usenet")
    if kind = "web" then return L("Web")
    if kind = "files" then return L("Archivos")
    return L("Todos")
end function

function Cloud_ProviderName(id as string) as string
    if id = "" then return L("Todos")
    return Deb_Name(id)
end function

function Cloud_Visible() as object
    out = []
    f = m.cloudFilter
    q = LCase(Str_Of(f.query).Trim())
    i = 0
    for each it in m.cloud.items
        ok = true
        if f.provider <> "" and Str_Of(it.provider) <> f.provider then ok = false
        if f.type <> "" and Str_Of(it.type) <> f.type then ok = false
        if ok and q <> "" and Instr(1, LCase(Str_Of(it.name)), q) = 0 then ok = false
        if ok then out.Push(i)
        i = i + 1
    end for
    return out
end function

function Cloud_Playable(it as object) as integer
    if type(it.files) = "roArray" then return it.files.Count()
    return -1
end function

function Cloud_Meta(it as object) as string
    parts = [Deb_Name(Str_Of(it.provider)), Cloud_TypeName(Str_Of(it.type))]
    status = Str_Of(it.status)
    if status = "" then status = L("Listo para reproducir")
    parts.Push(status)
    size = Cloud_Size(it.size)
    if size <> "" then parts.Push(size)
    return parts.Join("  •  ")
end function

function Cloud_FileLine(it as object) as string
    n = Cloud_Playable(it)
    if n = 0 then return L("Sin archivos reproducibles")
    if n = 1 then return L("1 archivo reproducible")
    if n > 1 then return L("{n} archivos reproducibles").Replace("{n}", n.ToStr())
    return ""
end function

function Cloud_Menu(id as string, data as object) as object
    if m.cloud = invalid then return goneMenu()
    if id = "cloud"
        menu = menuOf(L("Biblioteca en la nube"), L("Explora y reproduce lo que ya tienes en tus cuentas conectadas."))
        f = m.cloudFilter
        addEntry(menu, L("Proveedor") + ":  " + Cloud_ProviderName(f.provider), L("Elige de qué cuenta ver los archivos."), { act: "cloudProvider" })
        addEntry(menu, L("Tipo") + ":  " + Cloud_TypeName(f.type), L("Torrents, Usenet, descargas web o archivos."), { act: "cloudType" })
        query = Str_Of(f.query)
        searchLabel = L("Buscar en la nube")
        if query <> "" then searchLabel = searchLabel + ":  " + query
        addEntry(menu, searchLabel, L("Filtra por nombre lo que ya está cargado."), { act: "cloudSearch" })
        addEntry(menu, L("Actualizar biblioteca en la nube"), L("Vuelve a leer tus cuentas."), { act: "cloudRefresh" })
        for each err in m.cloud.errors
            addEntry(menu, Str_Of(err), "", { act: "cloudRefresh" })
        end for
        visible = Cloud_Visible()
        if visible.Count() = 0
            addEntry(menu, L("Aún no hay nada aquí"), L("No hay archivos reproducibles que coincidan con los filtros."), { act: "noop" })
            return menu
        end if
        for each i in visible
            it = m.cloud.items[i]
            detail = Cloud_FileLine(it)
            if detail <> "" then detail = detail + chr(10)
            addEntry(menu, Str_Of(it.name), detail + Cloud_Meta(it), { act: "cloudItem", index: i })
        end for
        return menu
    end if
    index = ToInt(data.index, -1)
    if index < 0 or index >= m.cloud.items.Count() then return goneMenu()
    it = m.cloud.items[index]
    menu = menuOf(L("Elige un archivo para reproducir"), Str_Of(it.name))
    j = 0
    for each f in it.files
        detail = Cloud_Size(f.size)
        spot = Cloud_Spot(Cloud_VideoId(it, f))
        if spot > 0 then detail = detail + "  ·  " + L("Continuar desde") + " " + Cloud_Clock(spot)
        addEntry(menu, Str_Of(f.name), detail, { act: "cloudPlay", index: index, file: j })
        j = j + 1
    end for
    return menu
end function

function Cloud_Action(act as string, a as object) as boolean
    if act = "cloudItem"
        index = ToInt(a.index, -1)
        if m.cloud = invalid or index < 0 or index >= m.cloud.items.Count() then return true
        it = m.cloud.items[index]
        if type(it.files) = "roArray"
            Cloud_PickItem(index)
        else
            Cloud_Run({ mode: "files", provider: Str_Of(it.provider), item: it, index: index }, L("Leyendo archivos..."))
        end if
        return true
    end if
    if act = "cloudPlay"
        Cloud_Play(ToInt(a.index, -1), ToInt(a.file, -1), false)
        return true
    end if
    if act = "cloudRefresh"
        Cloud_Open()
        return true
    end if
    if act = "cloudProvider"
        options = [""]
        for each p in m.cloud.providers
            options.Push(p.id)
        end for
        m.cloudFilter.provider = Cloud_Cycle(options, m.cloudFilter.provider)
        refreshMenu()
        return true
    end if
    if act = "cloudType"
        m.cloudFilter.type = Cloud_Cycle(["", "torrent", "usenet", "web", "files"], m.cloudFilter.type)
        refreshMenu()
        return true
    end if
    if act = "cloudSearch"
        showKeyboard("cloudSearch", L("Buscar en la nube"), Str_Of(m.cloudFilter.query), {})
        return true
    end if
    return false
end function

function Cloud_Keyboard(kind as string, text as string) as boolean
    if kind <> "cloudSearch" then return false
    if m.cloudFilter <> invalid then m.cloudFilter.query = text.Trim()
    refreshMenu()
    return true
end function

function Cloud_Cycle(options as object, current as string) as string
    for i = 0 to options.Count() - 1
        if options[i] = current then return options[(i + 1) mod options.Count()]
    end for
    return options[0]
end function

sub Cloud_PickItem(index as integer)
    it = m.cloud.items[index]
    if type(it.files) <> "roArray" or it.files.Count() = 0
        showMessage(L("Sin archivos reproducibles"), L("Este elemento no tiene un video que se pueda reproducir."))
        return
    end if
    if it.files.Count() = 1
        Cloud_Play(index, 0, false)
        return
    end if
    openMenu("cloudFiles", { index: index })
end sub

function Cloud_VideoId(it as object, f as object) as string
    return "cloud:" + Str_Of(it.provider) + ":" + Str_Of(it.type) + ":" + Str_Of(it.id) + ":" + Str_Of(f.id)
end function

function Cloud_Spot(videoId as string) as integer
    spots = St_Get("cloudSpots", {})
    if type(spots) <> "roAssociativeArray" then return 0
    e = spots[videoId]
    if type(e) <> "roAssociativeArray" then return 0
    return ToInt(e.p, 0)
end function

sub Cloud_SaveSpot(videoId as string, position as integer, total as integer)
    spots = St_Get("cloudSpots", {})
    if type(spots) <> "roAssociativeArray" then spots = {}
    if position < 10 or (total > 0 and position > total * 0.95)
        if not spots.DoesExist(videoId) then return
        spots.Delete(videoId)
    else
        spots[videoId] = { p: position, d: total, t: CreateObject("roDateTime").AsSeconds() }
    end if
    if spots.Count() > 200
        oldest = ""
        best = 0
        for each k in spots
            if oldest = "" or ToInt(spots[k].t, 0) < best
                oldest = k
                best = ToInt(spots[k].t, 0)
            end if
        end for
        spots.Delete(oldest)
    end if
    St_Set("cloudSpots", spots)
end sub

function Cloud_Clock(seconds as integer) as string
    h = Int(seconds / 3600)
    mm = Int((seconds mod 3600) / 60)
    ss = seconds mod 60
    if h > 0 then return h.ToStr() + ":" + Cloud_Pad(mm) + ":" + Cloud_Pad(ss)
    return mm.ToStr() + ":" + Cloud_Pad(ss)
end function

function Cloud_Pad(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function

function Cloud_NextInfo() as object
    c = m.ctx.cloudAt
    if c = invalid or m.cloud = invalid then return {}
    it = m.cloud.items[c.index]
    if it = invalid or type(it.files) <> "roArray" or c.file + 1 >= it.files.Count() then return {}
    nxt = it.files[c.file + 1]
    return { code: L("Archivo") + " " + (c.file + 2).ToStr(), title: Str_Of(nxt.name), thumb: "" }
end function

function Cloud_Next() as boolean
    c = m.ctx.cloudAt
    if c = invalid or Cloud_NextInfo().Count() = 0 then return false
    saveProgress()
    Cloud_Play(c.index, c.file + 1, true)
    return true
end function

sub Cloud_Play(index as integer, fileIndex as integer, fromStart as boolean)
    if m.cloud = invalid or index < 0 or index >= m.cloud.items.Count() then return
    it = m.cloud.items[index]
    if type(it.files) <> "roArray" or fileIndex < 0 or fileIndex >= it.files.Count() then return
    f = it.files[fileIndex]
    provider = Str_Of(it.provider)
    title = Str_Of(f.name)
    videoId = Cloud_VideoId(it, f)
    line = Deb_Name(provider)
    if it.files.Count() > 1 then line = line + "  ·  " + L("Archivo") + " " + (fileIndex + 1).ToStr() + "/" + it.files.Count().ToStr()
    m.ctx = {
        kind: "movie"
        metaId: "cloud:" + provider + ":" + Str_Of(it.id)
        videoId: videoId
        videoIds: []
        title: title
        poster: ""
        background: ""
        logo: ""
        description: Str_Of(it.name)
        rating: ""
        metaLine: line
        episodeLabel: ""
        fromStart: fromStart
        imdb: ""
        meta: invalid
        metaReady: true
        seasons: []
        subs: []
        pool: []
        bingePrefer: ""
        originalLang: ""
        nextAuto: false
        cloud: true
        cloudAt: { index: index, file: fileIndex }
        direct: true
        streams: [{ url: "", name: Deb_Name(provider), desc: title, addon: Deb_Name(provider), filename: title, headers: [], debrid: { cloud: provider, item: { id: Str_Of(it.id), kind: Str_Of(it.kind), param: Str_Of(it.param) }, file: { id: Str_Of(f.id), name: title } } }]
    }
    m.list.visible = false
    startAt = 0
    if not fromStart then startAt = Cloud_Spot(videoId)
    playStream(0, startAt)
end sub
