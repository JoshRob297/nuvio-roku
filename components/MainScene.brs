sub init()
    m.top.backgroundColor = "0x0C0C0FFF"
    m.top.backgroundUri = ""
    m.hero = m.top.findNode("hero")
    m.hero.observeField("immersive", "onHeroImmersive")
    m.homePage = m.top.findNode("homePage")
    m.homeRows = m.top.findNode("homeRows")
    m.emptyState = m.top.findNode("emptyState")
    m.emptyTitle = m.top.findNode("emptyTitle")
    m.emptyBody = m.top.findNode("emptyBody")
    m.emptyQr = m.top.findNode("emptyQr")
    m.searchPage = m.top.findNode("searchPage")
    m.searchText = m.top.findNode("searchText")
    m.searchStatus = m.top.findNode("searchStatus")
    m.searchRows = m.top.findNode("searchRows")
    m.libraryPage = m.top.findNode("libraryPage")
    m.libraryRows = m.top.findNode("libraryRows")
    m.libraryEmpty = m.top.findNode("libraryEmpty")
    m.nav = m.top.findNode("nav")
    m.details = m.top.findNode("details")
    m.list = m.top.findNode("listScreen")
    m.loginTimer = m.top.findNode("loginTimer")
    m.login = invalid
    m.loginPoll = invalid
    m.accountTask = invalid
    m.player = invalid
    m.playerVideo = invalid
    m.loading = m.top.findNode("loading")
    m.skeleton = m.top.findNode("skeleton")
    m.spinner = m.top.findNode("spinner")
    m.spinner.poster.uri = "pkg:/images/spinner.png"
    m.spinner.poster.width = 96
    m.spinner.poster.height = 96
    m.skeleton.observeField("visible", "onSkeletonVisible")
    m.loadingText = m.top.findNode("loadingText")
    m.loadingHint = m.top.findNode("loadingHint")
    m.heroTimer = m.top.findNode("heroTimer")
    m.expandTimer = m.top.findNode("expandTimer")
    m.autoTimer = m.top.findNode("autoTimer")
    m.subsWait = m.top.findNode("subsWait")
    m.streamsScreen = m.top.findNode("streamsScreen")
    m.sheet = m.top.findNode("sheet")
    if m.sheet <> invalid
        m.sheet.observeField("chosen", "onSheetChosen")
        m.sheet.observeField("closed", "onSheetClosed")
    end if
    m.toast = m.top.findNode("toast")
    m.screenHost = m.top.findNode("screenHost")
    m.playerHost = m.top.findNode("playerHost")
    m.overlayHost = m.top.findNode("overlayHost")
    m.expandedHost = m.top.findNode("expandedHost")
    m.gifHost = m.top.findNode("gifHost")

    ' Perfil de hardware antes de crear campos opcionales de GPU/memoria.
    m.global.addFields({ accent: "0x7C4DFFFF", clock24: false, alwaysBackdropLogo: false })
    m.perfProfile = DP_Apply(m.global)
    m.budget = DP_Budget(m.perfProfile)
    m.gifsEnabled = m.perfProfile <> "low"
    m.expandEnabled = Router_CanExpand(m.perfProfile)
    m.searchDraft = ""

    ' Pantallas/overlays lazy: se instancian bajo demanda y se desmontan al ocultarse.
    m.expanded = invalid
    m.ambient = invalid
    m.updatePrompt = invalid
    m.trailerPlayer = invalid
    m.livePage = invalid
    m.keyboard = invalid
    m.trackAuth = invalid
    m.profiles = m.top.findNode("profiles")
    if Shell_IsReal(m.profiles, "ProfilePicker")
        m.profiles.visible = false
        m.profiles.observeField("selected", "onProfileChosen")
    else
        m.profiles = Shell_Placeholder()
    end if
    m.settings = Shell_Placeholder()
    m.auth = Shell_Placeholder()
    m.pinPad = Shell_Placeholder()
    m.partyJoin = Shell_Placeholder()
    m.partyPanel = Shell_Placeholder()
    m.ratePanel = Shell_Placeholder()
    m.settingsOpen = false

    m.streamsOpen = false
    m.trailerOpen = false
    m.trailerTask = invalid
    m.cardTask = invalid
    m.cardItem = invalid
    m.searchTimer = m.top.findNode("searchTimer")
    m.top.findNode("searchHeading").font.size = 56
    L_Texts(["searchHeading", "searchHint", "searchStatus", "libraryEmpty", "loadingHint"])

    m.stack = []
    m.manifests = []
    m.catalogs = []
    m.ctx = {}
    m.metaCache = {}
    m.metaCacheCount = 0
    m.page = "home"
    m.area = "page"
    m.detailsOpen = false
    m.homeLoaded = false
    m.needsReload = false
    m.busy = false
    m.lastSaved = 0
    m.kbKind = ""
    m.kbData = {}
    m.lastQuery = ""
    m.heroItem = invalid
    m.heroNeedsReload = false
    m.heroTask = invalid
    m.catalogTask = invalid
    m.metaTask = invalid
    m.streamTask = invalid
    m.subtitleTask = invalid
    m.importTask = invalid
    m.netDiagTask = invalid
    m.searchTask = invalid
    m.autoPlay = false
    m.searchFocus = "keyboard"
    m.searchRoot = CreateObject("roSGNode", "ContentNode")

    m.global.addFields({ syncDirty: 0, corners: "auto", iptvGen: 0, passStar: false })
    St_IndexBootRead()
    m.global.addField("stVer", "integer", false)
    m.global.addField("stVerBig", "integer", false)
    Store_RefreshIndex()
    Profile_Persist(m.perfProfile)
    Mask_Global()
    m.global.observeField("syncDirty", "onSyncDirty")
    m.global.addField("activity", "boolean", true)
    m.global.addField("trackPush", "integer", false)
    m.global.observeField("trackPush", "onTrackPush")
    m.global.observeField("activity", "Ambient_Poke")
    if m.expandEnabled
        m.global.addFields({ expandShift: 0.0, expandIndex: -1 })
        m.global.addField("expandRow", "node", false)
    end if

    m.gifLayer = invalid
    m.gifArt = invalid
    m.gifPosters = []
    m.gifState = {}
    m.gifUrl = ""
    m.gifLoading = 0
    m.gifLoadNext = 0
    m.gifEnd = 0
    m.gifShown = -1
    m.gifPlayed = false
    if m.gifsEnabled
        m.global.addField("gifUrl", "string", false)
        m.global.addField("gifCard", "node", true)
        m.global.observeField("gifCard", "onGifCard")
        m.gifTimer = m.top.createChild("Timer")
        m.gifTimer.duration = 0.45
        m.gifTimer.repeat = false
        m.gifTimer.observeField("fire", "Gif_Show")
        m.gifWait = m.top.createChild("Timer")
        m.gifWait.duration = 7
        m.gifWait.repeat = false
        m.gifWait.observeField("fire", "onGifWait")
        m.gifTick = m.top.createChild("Timer")
        m.gifTick.duration = 0.1
        m.gifTick.repeat = true
        m.gifTick.observeField("fire", "onGifTick")
    else
        m.gifTimer = invalid
        m.gifWait = invalid
        m.gifTick = invalid
    end if

    m.ambientClock = CreateObject("roTimespan")
    m.ambientTimer = m.top.createChild("Timer")
    m.ambientTimer.duration = 10
    m.ambientTimer.repeat = true
    m.ambientTimer.observeField("fire", "onAmbientTimer")
    m.ambientTimer.control = "start"
    m.pushTimer = m.top.createChild("Timer")
    m.pushTimer.duration = 8
    m.pushTimer.observeField("fire", "onPushTimer")
    m.progressTimer = m.top.createChild("Timer")
    m.progressTimer.duration = 300
    m.progressTimer.repeat = true
    m.progressTimer.observeField("fire", "onProgressTimer")
    m.progressTimer.control = "start"
    m.progressSoon = m.top.createChild("Timer")
    m.progressSoon.duration = 12
    m.progressSoon.observeField("fire", "onProgressTimer")

    m.expandTimer.observeField("fire", "onExpandTimer")
    m.autoTimer.observeField("fire", "onAutoTimer")
    m.subsWait.observeField("fire", "onSubsWait")
    m.streamsScreen.observeField("event", "onStreamsEvent")
    for each rows in [m.homeRows, m.searchRows, m.libraryRows]
        rows.rowLabelFont.size = 32
        rows.observeField("rowItemSelected", "onRowSelected")
        rows.observeField("rowItemFocused", "onRowFocused")
        rows.observeField("currFocusRow", "onRowsMove")
    end for

    Disc_Setup()
    m.searchTimer.observeField("fire", "onSearchTimer")
    m.heroTimer.observeField("fire", "onHeroTimer")

    m.nav.observeField("chosen", "onNavChosen")
    m.nav.observeField("leave", "onNavLeave")
    m.reminderCard = m.top.findNode("reminderCard")
    m.remindTimer = m.top.findNode("remindTimer")
    if m.remindTimer <> invalid
        m.remindTimer.observeField("fire", "Live_CheckReminders")
        m.remindTimer.control = "start"
    end if
    if Live_On() then m.nav.live = true
    m.details.observeField("selected", "onDetailsSelected")
    m.details.observeField("back", "onDetailsBack")
    m.details.observeField("visible", "onDetailsVisibleShell")
    m.list.observeField("selected", "onListSelected")
    m.list.observeField("back", "onListBack")
    m.loginTimer.observeField("fire", "onLoginTimer")
    ' PlayerScreen es lazy: Player_Ensure() crea nodo+Video al reproducir (ver Playback.brs).
    m.scrobbleState = ""

    startServer()

    applyTheme()
    if Auth_ShouldGate()
        Auth_Ensure()
        Auth_Open("onboarding")
    else
        Profile_Startup()
    end if
    if Shell_OverlayVisible(m.auth, "AuthScreen") or Shell_OverlayVisible(m.profiles, "ProfilePicker") then Launch_Done()
    startQuietSync()
    Update_Start()
    m.uiClock = CreateObject("roTimespan")
    m.uiWatch = m.top.createChild("Timer")
    m.uiWatch.duration = 0.5
    m.uiWatch.repeat = true
    m.uiWatch.observeField("fire", "onUiWatch")
    if m.perfProfile <> "low" then m.uiWatch.control = "start"
    Log_Start()
end sub

' ---------------- Shell / Router lazy ----------------
function Shell_Placeholder() as object
    g = CreateObject("roSGNode", "Group")
    if g <> invalid then g.visible = false
    return g
end function

function Shell_IsReal(node as dynamic, kind as string) as boolean
    if node = invalid then return false
    try
        if kind = "ProfilePicker" then return node.hasField("profiles")
        if kind = "ProfilePin" then return node.hasField("cancel")
        if kind = "SettingsScreen" then return node.hasField("reset")
        if kind = "AuthScreen" then return node.hasField("qr")
        if kind = "TrackAuth" then return node.hasField("info")
        if kind = "PartyJoin" then return node.hasField("busy")
        if kind = "PartyPanel" then return node.hasField("state")
        if kind = "RatePanel" then return node.hasField("data")
        return node.subtype() = kind
    catch e
        return false
    end try
end function

function Shell_OverlayVisible(node as dynamic, kind as string) as boolean
    if not Shell_IsReal(node, kind) then return false
    if not node.visible then return false
    return Router_IsMounted(node)
end function

sub onScreenReady()
    if not Bool_Of(m.top.screenReady, false) then return
    focusCurrent()
    fc = m.top.focusedChild
    fdesc = "none"
    if fc <> invalid
        fdesc = Str_Of(fc.subtype()) + "#" + Str_Of(fc.id)
    end if
    pOk = Shell_OverlayVisible(m.profiles, "ProfilePicker")
    aOk = Shell_OverlayVisible(m.auth, "AuthScreen")
    Dbg_Log("shell ready page=" + Str_Of(m.page) + " area=" + Str_Of(m.area) + " profiles=" + pOk.ToStr() + " auth=" + aOk.ToStr() + " overlay=" + overlayOpen().ToStr() + " focus=" + fdesc)
end sub

sub Shell_CleanupHidden()
    if m.profiles <> invalid and Shell_IsReal(m.profiles, "ProfilePicker") and not m.profiles.visible then Profile_Unload()
    if m.settings <> invalid and Shell_IsReal(m.settings, "SettingsScreen") and not Bool_Of(m.settingsOpen, false) and not m.settings.visible then Settings_Unload()
    if m.auth <> invalid and Shell_IsReal(m.auth, "AuthScreen") and not m.auth.visible then Auth_Unload()
    if m.trackAuth <> invalid and Shell_IsReal(m.trackAuth, "TrackAuth") and not m.trackAuth.visible then TrackAuth_Unload()
    if m.partyJoin <> invalid and Shell_IsReal(m.partyJoin, "PartyJoin") and not m.partyJoin.visible then PartyJoin_Unload()
    if m.partyPanel <> invalid and Shell_IsReal(m.partyPanel, "PartyPanel") and not m.partyPanel.visible then PartyPanel_Unload()
    if m.pinPad <> invalid and Shell_IsReal(m.pinPad, "ProfilePin") and not m.pinPad.visible and not Live_PageActive() then Pin_Unload()
    if m.expanded <> invalid and not m.expanded.open then Expanded_Unload()
    if m.updatePrompt <> invalid and not m.updatePrompt.visible then Update_Unload()
    if m.ambient <> invalid and not m.ambient.active then Ambient_Unload()
    if m.livePage <> invalid and not m.livePage.visible and not m.livePage.active and not Bool_Of(m.liveWatchOn, false) and m.page <> "live" and not Bool_Of(m.settingsOpen, false) then Live_Unload()
    if m.ratePanel <> invalid and Shell_IsReal(m.ratePanel, "RatePanel") and not m.ratePanel.visible and not m.detailsOpen and not Player_IsOpen() then RatePanel_Unload()
    if m.trailerPlayer <> invalid and not Bool_Of(m.trailerOpen, false) and (m.details = invalid or not m.details.visible) then Trailer_Unload()
    if m.keyboard <> invalid and m.page <> "search" and m.page <> "discover" then Keyboard_Unload()
end sub

function Live_PageActive() as boolean
    if Bool_Of(m.liveWatchOn, false) then return true
    if m.livePage <> invalid and (m.livePage.visible or m.livePage.active) then return true
    return false
end function

function Shell_ShowPage(name as string)
    if name = "live" and Live_On() then Live_Ensure()
    if name = "search" or name = "discover" then Keyboard_Ensure()
    showPage(name)
    if name <> "search" and name <> "discover" then Keyboard_Unload()
    Shell_CleanupHidden()
end function

sub Keyboard_Ensure()
    if m.keyboard <> invalid then return
    holder = m.top.findNode("keyboardHolder")
    if holder = invalid then return
    kb = CreateObject("roSGNode", "MiniKeyboard")
    if kb = invalid then kb = CreateObject("roSGNode", "Keyboard")
    if kb = invalid then return
    if kb.hasField("textEditBox") and kb.textEditBox <> invalid then kb.textEditBox.maxTextLength = 100
    if Str_Of(m.searchDraft) <> "" then kb.text = Str_Of(m.searchDraft)
    holder.appendChild(kb)
    kb.observeField("text", "onSearchText")
    m.keyboard = kb
end sub

sub Keyboard_Unload()
    if m.keyboard = invalid then return
    kb = m.keyboard
    m.keyboard = invalid
    if m.searchTimer <> invalid then m.searchTimer.control = "stop"
    try
        if kb.hasField("text") then m.searchDraft = Str_Of(kb.text)
        kb.unobserveField("text")
        p = kb.getParent()
        if p <> invalid then p.removeChild(kb)
    catch e
    end try
end sub

sub Live_Ensure()
    if m.livePage <> invalid then return
    if not Live_On() then return
    node = Router_Create(m.screenHost, "LiveScreen")
    if node = invalid then return
    node.id = "livePage"
    node.visible = false
    m.livePage = node
    Router_Mount(m.screenHost, node)
    node.observeField("event", "onLiveEvent")
    Pin_Ensure()
    if Live_Lists().Count() > 0 then node.reload = true
end sub

sub Live_Unload()
    if m.livePage = invalid then return
    node = m.livePage
    m.livePage = invalid
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub Expanded_Ensure()
    if m.expanded = invalid
        m.expanded = Router_Create(m.expandedHost, "ExpandedCard")
        if m.expanded = invalid then return
        m.expanded.id = "expanded"
    end if
    Router_Mount(m.expandedHost, m.expanded)
end sub

sub Expanded_Unload()
    if m.expanded = invalid then return
    node = m.expanded
    m.expanded = invalid
    Router_Detach(node)
end sub

sub Ambient_Ensure()
    if m.ambient = invalid
        m.ambient = Router_Create(m.overlayHost, "AmbientMode")
        if m.ambient = invalid then return
        m.ambient.id = "ambient"
        m.ambient.visible = false
        m.ambient.observeField("closed", "Ambient_Close")
    end if
    Router_Mount(m.overlayHost, m.ambient)
end sub

sub Ambient_Unload()
    if m.ambient = invalid then return
    node = m.ambient
    m.ambient = invalid
    try
        node.unobserveField("closed")
    catch e
    end try
    Router_Detach(node)
end sub

sub Update_Ensure()
    if m.updatePrompt = invalid
        m.updatePrompt = Router_Create(m.overlayHost, "UpdatePrompt")
        if m.updatePrompt = invalid then return
        m.updatePrompt.id = "updatePrompt"
        m.updatePrompt.visible = false
        m.updatePrompt.observeField("event", "onUpdateEvent")
    end if
    Router_Mount(m.overlayHost, m.updatePrompt)
end sub

sub Update_Unload()
    if m.updatePrompt = invalid then return
    node = m.updatePrompt
    m.updatePrompt = invalid
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub Profile_Ensure()
    if not Shell_IsReal(m.profiles, "ProfilePicker")
        node = Router_Create(m.overlayHost, "ProfilePicker")
        if node = invalid
            Dbg_Log("shell Profile_Ensure failed")
            m.profiles = Shell_Placeholder()
            return
        end if
        m.profiles = node
        m.profiles.id = "profiles"
        m.profiles.visible = false
        m.profiles.observeField("selected", "onProfileChosen")
    end if
    Router_Mount(m.overlayHost, m.profiles)
end sub

sub Profile_Unload()
    if not Shell_IsReal(m.profiles, "ProfilePicker") then return
    node = m.profiles
    m.profiles = Shell_Placeholder()
    try
        node.unobserveField("selected")
    catch e
    end try
    Router_Detach(node)
end sub

sub Pin_Ensure()
    if not Shell_IsReal(m.pinPad, "ProfilePin")
        node = Router_Create(m.overlayHost, "ProfilePin")
        if node = invalid
            Dbg_Log("shell Pin_Ensure failed")
            m.pinPad = Shell_Placeholder()
            return
        end if
        m.pinPad = node
        m.pinPad.id = "pinPad"
        m.pinPad.visible = false
        m.pinPad.observeField("pin", "onPinEntered")
        m.pinPad.observeField("cancel", "onPinCancel")
    end if
    Router_Mount(m.overlayHost, m.pinPad)
end sub

sub Pin_Unload()
    if not Shell_IsReal(m.pinPad, "ProfilePin") then return
    node = m.pinPad
    m.pinPad = Shell_Placeholder()
    try
        node.unobserveField("pin")
        node.unobserveField("cancel")
    catch e
    end try
    Router_Detach(node)
end sub

sub Settings_Ensure()
    if not Shell_IsReal(m.settings, "SettingsScreen")
        node = Router_Create(m.screenHost, "SettingsScreen")
        if node = invalid
            Dbg_Log("shell Settings_Ensure failed")
            m.settings = Shell_Placeholder()
            return
        end if
        m.settings = node
        m.settings.id = "settings"
        m.settings.visible = false
        m.settings.accent = Str_Of(m.accent)
        m.settings.observeField("event", "onSettingsEventShell")
        m.settings.observeField("back", "onSettingsBackShell")
        m.settings.observeField("leave", "onSettingsLeaveShell")
    end if
    Router_Mount(m.screenHost, m.settings)
end sub

sub Settings_Unload()
    if not Shell_IsReal(m.settings, "SettingsScreen") then return
    node = m.settings
    m.settings = Shell_Placeholder()
    try
        node.unobserveField("event")
        node.unobserveField("back")
        node.unobserveField("leave")
    catch e
    end try
    Router_Detach(node)
end sub

sub Auth_Ensure()
    if not Shell_IsReal(m.auth, "AuthScreen")
        node = Router_Create(m.overlayHost, "AuthScreen")
        if node = invalid
            Dbg_Log("shell Auth_Ensure failed")
            m.auth = Shell_Placeholder()
            return
        end if
        m.auth = node
        m.auth.id = "auth"
        m.auth.visible = false
        m.auth.observeField("event", "onAuthEvent")
    end if
    Router_Mount(m.overlayHost, m.auth)
end sub

sub Auth_Unload()
    if not Shell_IsReal(m.auth, "AuthScreen") then return
    node = m.auth
    m.auth = Shell_Placeholder()
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub TrackAuth_Ensure()
    if Local_IsRealTrackAuth() then
        Router_Mount(m.overlayHost, m.trackAuth)
        try
            m.trackAuth.callFunc("onMount")
        catch e
        end try
        return
    end if
    m.trackAuth = Router_Create(m.overlayHost, "TrackAuth")
    if m.trackAuth = invalid then return
    m.trackAuth.id = "trackAuth"
    m.trackAuth.visible = false
    m.trackAuth.observeField("event", "onTrackAuthEvent")
    Router_Mount(m.overlayHost, m.trackAuth)
end sub

sub TrackAuth_Unload()
    if not Local_IsRealTrackAuth() then return
    node = m.trackAuth
    m.trackAuth = invalid
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

function Local_IsRealTrackAuth() as boolean
    return Shell_IsReal(m.trackAuth, "TrackAuth")
end function

sub PartyJoin_Ensure()
    if not Shell_IsReal(m.partyJoin, "PartyJoin")
        node = Router_Create(m.overlayHost, "PartyJoin")
        if node = invalid
            Dbg_Log("shell PartyJoin_Ensure failed")
            m.partyJoin = Shell_Placeholder()
            return
        end if
        m.partyJoin = node
        m.partyJoin.id = "partyJoin"
        m.partyJoin.visible = false
        m.partyJoin.observeField("event", "onPartyJoinEventShell")
    end if
    Router_Mount(m.overlayHost, m.partyJoin)
end sub

sub PartyJoin_Unload()
    if not Shell_IsReal(m.partyJoin, "PartyJoin") then return
    node = m.partyJoin
    m.partyJoin = Shell_Placeholder()
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub PartyPanel_Ensure()
    if not Shell_IsReal(m.partyPanel, "PartyPanel")
        node = Router_Create(m.overlayHost, "PartyPanel")
        if node = invalid
            Dbg_Log("shell PartyPanel_Ensure failed")
            m.partyPanel = Shell_Placeholder()
            return
        end if
        m.partyPanel = node
        m.partyPanel.id = "partyPanel"
        m.partyPanel.visible = false
        m.partyPanel.observeField("event", "onPartyPanelEventShell")
    end if
    Router_Mount(m.overlayHost, m.partyPanel)
end sub

sub PartyPanel_Unload()
    if not Shell_IsReal(m.partyPanel, "PartyPanel") then return
    node = m.partyPanel
    m.partyPanel = Shell_Placeholder()
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub RatePanel_Ensure()
    if not Shell_IsReal(m.ratePanel, "RatePanel")
        node = Router_Create(m.overlayHost, "RatePanel")
        if node = invalid
            Dbg_Log("shell RatePanel_Ensure failed")
            m.ratePanel = Shell_Placeholder()
            return
        end if
        m.ratePanel = node
        m.ratePanel.id = "ratePanel"
        m.ratePanel.visible = false
        m.ratePanel.observeField("result", "onRatePanel")
    end if
    Router_Mount(m.overlayHost, m.ratePanel)
end sub

sub RatePanel_Unload()
    if not Shell_IsReal(m.ratePanel, "RatePanel") then return
    node = m.ratePanel
    m.ratePanel = Shell_Placeholder()
    try
        node.unobserveField("result")
    catch e
    end try
    Router_Detach(node)
end sub

sub Trailer_Ensure()
    if m.trailerPlayer = invalid
        m.trailerPlayer = Router_Create(m.overlayHost, "TrailerPlayer")
        if m.trailerPlayer = invalid then return
        m.trailerPlayer.id = "trailerPlayer"
        m.trailerPlayer.observeField("event", "onTrailerEventShell")
    end if
    m.trailerPlayer.visible = false
    Router_Mount(m.overlayHost, m.trailerPlayer)
end sub

sub Trailer_Unload()
    if m.trailerPlayer = invalid then return
    node = m.trailerPlayer
    m.trailerPlayer = invalid
    try
        node.unobserveField("event")
    catch e
    end try
    Router_Detach(node)
end sub

sub onSettingsEventShell()
    ev = m.settings.event
    row = ""
    if type(ev) = "roAssociativeArray" then row = Str_Of(ev.row)
    if row = "nuvioLogin" then Auth_Ensure()
    if row = "partyJoin" then PartyJoin_Ensure()
    TrackAuth_Ensure()
    onSettingsEvent()
    Shell_CleanupHidden()
end sub

sub onSettingsBackShell()
    onSettingsBack()
    Shell_CleanupHidden()
end sub

sub onSettingsLeaveShell()
    onSettingsLeave()
end sub

sub onPlayerEventShell()
    if m.player = invalid or Bool_Of(m.playerCleanupPending, false) or not Player_IsOpen() then return
    ev = m.player.event
    kind = ""
    if type(ev) = "roAssociativeArray" then kind = Str_Of(ev.type)
    if kind = "party" then PartyPanel_Ensure()
    onPlayerEvent()
    Shell_CleanupHidden()
end sub

sub onDetailsVisibleShell()
    if m.details = invalid then return
    if m.details.visible
        RatePanel_Ensure()
        Trailer_Ensure()
    else
        Shell_CleanupHidden()
    end if
end sub

sub onTrailerEventShell()
    onTrailerEvent()
end sub

sub onPartyJoinEventShell()
    onPartyJoinEvent()
    Shell_CleanupHidden()
end sub

sub onPartyPanelEventShell()
    onPartyPanelEvent()
    Shell_CleanupHidden()
end sub

sub Store_RefreshIndex()
    if m.storeIndexTask <> invalid then return
    St_IndexScanBegin()
    m.storeIndexTask = CreateObject("roSGNode", "StoreIndexTask")
    if m.storeIndexTask = invalid then return
    m.storeIndexTask.observeField("result", "onStoreIndexDone")
    m.storeIndexTask.control = "RUN"
end sub

sub onStoreIndexDone()
    task = m.storeIndexTask
    if task = invalid then return
    m.storeIndexTask = invalid
    task.unobserveField("result")
    r = task.result
    files = {}
    if type(r) = "roAssociativeArray" and type(r.files) = "roAssociativeArray" then files.Append(r.files)
    St_IndexSync(files)
    if type(r) = "roAssociativeArray" and Str_Of(r.error) <> "" then Dbg_Log("store index " + Str_Of(r.error))
    St_Bump()
    St_Bump("reg_progress_")
end sub


function Profile_MemTight() as boolean
    try
        if m.memTightClock = invalid then m.memTightClock = CreateObject("roTimespan")
        now = m.memTightClock.TotalMilliseconds()
        if m.memTightAt <> invalid and now - ToInt(m.memTightAt, 0) < 5000 then return Bool_Of(m.memTightVal, false)
        m.memTightAt = now
        m.memTightVal = DP_MemTightLive()
        return m.memTightVal
    catch e
        return false
    end try
end function

sub Profile_TrimMemory()
    if m.memTightClock = invalid then m.memTightClock = CreateObject("roTimespan")
    now = m.memTightClock.TotalMilliseconds()
    if m.memTrimAt <> invalid and now - ToInt(m.memTrimAt, 0) < 15000 then return
    m.memTrimAt = now
    Poster_Stop()
    m.metaCache = {}
    m.metaCacheCount = 0
    m.logoCache = {}
    m.posterMap = {}
    m.posterOrder = []
    Memory_TrimHidden()
    Dbg_Log("memory trim proactive" + Dbg_Mem() + " profile=" + Str_Of(m.perfProfile))
end sub

sub Memory_TrimHidden()
    if m.details <> invalid and (not Bool_Of(m.detailsOpen, false) or not m.details.visible)
        try
            m.details.callFunc("Details_Reset")
        catch e
        end try
    end if
    if m.streamsScreen <> invalid and not Bool_Of(m.streamsOpen, false)
        try
            m.streamsScreen.callFunc("Purge")
        catch e
        end try
    end if
    if m.list <> invalid and not m.list.visible and m.list.hasField("config") then m.list.config = {}
    if m.searchRows <> invalid and m.page <> "search"
        if m.searchTask <> invalid
            try
                m.searchTask.unobserveField("row")
                m.searchTask.unobserveField("done")
                m.searchTask.control = "STOP"
            catch e
            end try
            m.searchTask = invalid
        end if
        m.searchRows.content = invalid
        m.searchRows.visible = false
        m.searchRoot = CreateObject("roSGNode", "ContentNode")
        m.lastQuery = ""
    end if
    if m.discoverRows <> invalid and m.page <> "discover"
        if m.discTask <> invalid
            try
                m.discTask.unobserveField("result")
                m.discTask.control = "STOP"
            catch e
            end try
            m.discTask = invalid
        end if
        m.discoverRows.content = invalid
        m.discoverRows.visible = false
        if type(m.disc) = "roAssociativeArray"
            m.disc.ready = false
            m.disc.items = []
            m.disc.skip = 0
            m.disc.loading = false
        end if
    end if
    if m.libraryRows <> invalid and m.page <> "library" and m.page <> "folder" then m.libraryRows.content = invalid
    usesHero = (m.page = "home" or m.page = "folder")
    covered = not usesHero or not m.hero.visible or overlayOpen() or (m.details <> invalid and m.details.visible)
    if covered and m.hero <> invalid
        try
            m.hero.callFunc("Hero_Release")
            m.heroNeedsReload = true
        catch e
        end try
    end if
    if m.player <> invalid
        try
            m.player.callFunc("Player_ArtPurge")
        catch e
        end try
    end if
end sub

sub Hero_RestoreIfNeeded()
    if not Bool_Of(m.heroNeedsReload, false) then return
    if (m.page <> "home" and m.page <> "folder") or m.hero = invalid or not m.hero.visible then return
    if overlayOpen() then return
    if m.details <> invalid and m.details.visible then return
    m.heroNeedsReload = false
    rows = invalid
    if m.page = "home" then rows = m.homeRows else if m.page = "folder" then rows = m.libraryRows
    if rows <> invalid and rows.visible and rows.content <> invalid and rows.content.getChildCount() > 0
        showHeroFor(getRowItem(rows, rows.rowItemFocused))
    end if
end sub

sub Profile_Persist(p as string)
    prof = Perf_NormalizeProfile(p)
    if prof = "" then prof = "low"
    if Str_Of(m.profilePersisted) = prof then return
    m.profilePersisted = prof
    try
        St_QueueSectionReg("nuviotv_perf", "profile", prof)
        St_TaskSend()
    catch e
    end try
end sub

sub Profile_Reapply()
    old = Str_Of(m.perfProfile)
    m.perfProfile = DP_Apply(m.global)
    m.budget = DP_Budget(m.perfProfile)
    m.gifsEnabled = (m.perfProfile <> "low") and (m.gifTimer <> invalid)
    m.expandEnabled = Router_CanExpand(m.perfProfile) and m.global <> invalid and m.global.hasField("expandShift")
    if m.uiWatch <> invalid
        if m.perfProfile = "low"
            m.uiWatch.control = "stop"
        else if m.uiWatch.control <> "start"
            m.uiWatch.control = "start"
        end if
    end if
    m.gifUrl = ""
    Gif_Hide()
    hideExpanded()
    Profile_Persist(m.perfProfile)
    Dbg_Log("profile " + old + " -> " + Str_Of(m.perfProfile) + " override=" + Perf_ProfileOverride() + " detected=" + Str_Of(DP_Snapshot().detected))
end sub

sub Log_Start()
    dev = CreateObject("roDeviceInfo")
    os = dev.GetOSVersion()
    osText = ""
    if type(os) = "roAssociativeArray" then osText = Str_Of(os.major) + "." + Str_Of(os.minor) + "." + Str_Of(os.revision)
    spec = DP_Snapshot()
    mem = Dbg_Mem()
    lite = ""
    if App_Lite() then lite = " lite"
    Dbg_Log("start " + App_Version() + " " + App_Edition() + lite + "  " + Str_Of(dev.GetModelDisplayName()) + " (" + Str_Of(dev.GetModel()) + ")  os=" + osText + "  gfx=" + Str_Of(dev.GetGraphicsPlatform()) + "  profile=" + Str_Of(m.perfProfile) + "  detected=" + Str_Of(spec.detected) + "  override=" + Str_Of(spec.override) + "  light=" + Perf_Light().ToStr() + " mode=" + Perf_Mode() + mem + " limitKb=" + Perf_SafeInt(spec.memLimitKb, 0).ToStr() + " availKb=" + Perf_SafeInt(spec.memAvailKb, 0).ToStr() + " used=" + Perf_SafeInt(spec.memPct, -1).ToStr() + "% level=" + Str_Of(spec.memLevel) + " hevc=" + DP_BoolText(spec.hevc) + " 4k=" + DP_BoolText(spec.k4))
end sub

sub onSyncDirty()
    m.lastAct = "onSyncDirty"
    if St_Integrations().nuvioAccess = "" then return
    m.pushTimer.control = "stop"
    m.pushTimer.control = "start"
end sub

sub onPushTimer()
    m.lastAct = "onPushTimer"
    if m.accountTask <> invalid or m.pushTask <> invalid
        m.pushTimer.control = "start"
        return
    end if
    m.pushTask = CreateObject("roSGNode", "AccountTask")
    m.pushTask.mode = "nuvioPush"
    m.pushTask.observeField("result", "onPushDone")
    m.pushTask.control = "RUN"
end sub

sub onPushDone()
    m.lastAct = "onPushDone"
    m.pushTask = invalid
end sub

sub startServer()
    m.server = CreateObject("roSGNode", "ServerTask")
    m.server.observeField("changed", "onServerChanged")
    m.server.observeField("state", "onServerState")
    if m.serverNames <> invalid then m.server.addonNames = m.serverNames
    if m.catalogs <> invalid then m.server.catalogs = m.catalogs
    m.server.control = "RUN"
end sub

sub onServerState()
    m.lastAct = "onServerState"
    if m.server = invalid then return
    st = m.server.state
    if st = "stop" or st = "done"
        m.server.unobserveField("changed")
        m.server.unobserveField("state")
        m.server = invalid
        if m.serverRestarts = invalid then m.serverRestarts = 0
        if m.serverRestarts < 20
            m.serverRestarts = m.serverRestarts + 1
            startServer()
        end if
    end if
end sub

sub applyTheme()
    m.prefs = St_Prefs()
    if m.disc <> invalid then Disc_Location()
    m.accent = "0x" + m.prefs.accent + "FF"
    m.global.accent = m.accent
    m.global.clock24 = Bool_Of(St_Pref("clock24"), false)
    if m.global.hasField("alwaysBackdropLogo") then m.global.alwaysBackdropLogo = Bool_Of(St_Pref("alwaysBackdropLogo"), false)
    if m.list <> invalid then m.list.accent = m.accent
    if m.settings <> invalid and m.settings.hasField("accent") then m.settings.accent = m.accent
    if m.details <> invalid then m.details.accent = m.accent
    if m.player <> invalid then m.player.accent = m.accent
    m.nav.accent = m.accent
    m.nav.modern = Bool_Of(St_Pref("navModern"), false)
    m.nav.blur = Bool_Of(St_Pref("navBlur"), false)
    m.nav.collapsed = Bool_Of(St_Pref("navCollapsed"), false)
    if m.streamsScreen <> invalid then m.streamsScreen.accent = m.accent
    m.ui = {
        expandOn: Bool_Of(St_Pref("expandPoster"), true)
        expandDelay: ToInt(St_Pref("expandDelay"), 3)
        expandTrailer: Bool_Of(St_Pref("expandTrailer"), false)
        expandMuted: Bool_Of(St_Pref("expandMuted"), true)
        trailerTarget: Str_Of(St_Pref("trailerTarget"))
    }
    if m.ui.expandDelay < 1 then m.ui.expandDelay = 1
    Grid_Layout()
    profile = St_ActiveProfile()
    m.nav.profileName = Str_Glyphs(Str_Of(profile.name))
    m.nav.profileColor = St_ProfileColor(St_ActiveProfileIndex())
    m.nav.profileAvatar = Str_Of(profile.avatar)
    if m.playerVideo <> invalid
        if m.prefs.captions
            m.playerVideo.globalCaptionMode = "On"
        else
            m.playerVideo.globalCaptionMode = "Off"
        end if
    end if
end sub

sub showProfiles()
    Shell_CleanupHidden()
    Profile_Ensure()
    profiles = St_Profiles()
    if not Shell_IsReal(m.profiles, "ProfilePicker") or not Router_IsMounted(m.profiles)
        Dbg_Log("shell profiles unavailable; entering default profile")
        if profiles.Count() > 0 then Profile_Enter(profiles[0].id)
        return
    end if
    list = []
    for i = 0 to profiles.Count() - 1
        list.Push({ id: profiles[i].id, name: profiles[i].name, color: St_ProfileColor(i), avatar: Str_Of(profiles[i].avatar), pin: profiles[i].pin = true })
    end for
    m.profiles.profiles = list
    m.profiles.visible = true
    if not Shell_OverlayVisible(m.pinPad, "ProfilePin") then m.profiles.setFocus(true)
end sub

sub Profile_Startup()
    st = St_Settings()
    profiles = St_Profiles()
    idx = St_ProfileIndex(profiles, Str_Of(st.active))
    if not Bool_Of(st.rememberProfile, false) or idx < 0
        showProfiles()
        return
    end if
    if profiles[idx].pin = true and St_Integrations().nuvioAccess <> ""
        showProfiles()
        Pin_Open(profiles[idx])
        return
    end if
    Profile_Enter(profiles[idx].id)
end sub

sub onProfileChosen()
    m.lastAct = "onProfileChosen"
    pid = m.profiles.selected
    if pid = "__add"
        showKeyboard("pickerProfile", L("Nombre del perfil"), "", {})
        return
    end if
    profiles = St_Profiles()
    idx = St_ProfileIndex(profiles, pid)
    if idx >= 0 and profiles[idx].pin = true and St_Integrations().nuvioAccess <> ""
        Pin_Open(profiles[idx])
        return
    end if
    Profile_Enter(pid)
end sub

sub Pin_Open(profile as object)
    Pin_Ensure()
    if not Shell_IsReal(m.pinPad, "ProfilePin") or not Router_IsMounted(m.pinPad)
        Dbg_Log("shell pinPad unavailable")
        return
    end if
    m.pinProfile = profile
    m.pinPad.name = Str_Of(profile.name)
    m.pinPad.error = ""
    m.pinPad.working = false
    m.pinPad.visible = true
    m.pinPad.setFocus(true)
end sub

sub Pin_Close()
    if Shell_IsReal(m.pinPad, "ProfilePin") then m.pinPad.visible = false
    m.pinTask = invalid
    if not Live_PageActive() then
        Pin_Unload()
    end if
    if Shell_IsReal(m.profiles, "ProfilePicker") then m.profiles.setFocus(true)
end sub

sub onPinCancel()
    m.lastAct = "onPinCancel"
    if Live_PinCancel() then return
    Pin_Close()
end sub

sub onPinEntered()
    m.lastAct = "onPinEntered"
    if Live_PinEntered() then return
    if m.pinProfile = invalid or m.pinPad.pin = "" then return
    m.pinPad.working = true
    m.pinTask = CreateObject("roSGNode", "AccountTask")
    m.pinTask.mode = "verifyPin"
    m.pinTask.params = { remote: ToInt(m.pinProfile.remote, 0), pin: m.pinPad.pin }
    m.pinTask.observeField("result", "onPinVerified")
    m.pinTask.control = "RUN"
end sub

sub onPinVerified(event as object)
    m.lastAct = "onPinVerified"
    task = event.getRoSGNode()
    if m.pinTask = invalid or not task.isSameNode(m.pinTask) then return
    m.pinTask = invalid
    r = task.result
    m.pinPad.working = false
    if r = invalid or r.ok <> true
        msg = L("No se pudo verificar el PIN. Intenta de nuevo.")
        if r <> invalid and Str_Of(r.error) <> "" then msg = r.error
        m.pinPad.error = msg
        return
    end if
    if r.unlocked = true
        pid = m.pinProfile.id
        m.pinPad.visible = false
        Pin_Unload()
        Profile_Enter(pid)
        return
    end if
    if ToInt(r.retry, 0) > 0
        m.pinPad.error = L("Perfil bloqueado. Intenta de nuevo en") + " " + ToInt(r.retry, 0).ToStr() + " s."
    else
        m.pinPad.error = L("PIN incorrecto. Intenta de nuevo.")
    end if
end sub

sub Profile_Enter(pid as string)
    changed = St_Settings().active <> pid or not m.homeLoaded
    St_SetActiveProfile(pid)
    m.profiles.visible = false
    Profile_Unload()
    applyTheme()
    if changed
        m.needsReload = true
        m.stack.Clear()
        if m.list <> invalid then m.list.visible = false
        closeDetails(false)
        m.homeRows.content = invalid
        m.homeRows.visible = false
        m.cwSig = ""
        m.cwRowCount = -1
        m.area = "page"
        Shell_ShowPage("home")
        if not m.homeRows.isInFocusChain() and not overlayOpen() then Focus_Scene()
        startQuietSync()
    else
        focusCurrent()
        Deep_Try()
    end if
end sub

sub loadHome()
    applyTheme()
    if not Bool_Of(m.homeLoaded, false) then Progress_Soon()
    m.homeLoaded = true
    m.needsReload = false
    m.emptyState.visible = false
    m.loadingHint.visible = false
    hasRows = m.homeRows.content <> invalid and m.homeRows.content.getChildCount() > 0 and m.homeRows.visible
    if not hasRows
        m.homeRows.visible = false
        m.hero.visible = false
        m.skeleton.visible = m.page = "home"
    end if
    if m.catalogTask <> invalid
        m.catalogTask.unobserveField("content")
        m.catalogTask.unobserveField("early")
        m.catalogTask.control = "STOP"
    end if
    m.catalogTask = CreateObject("roSGNode", "CatalogTask")
    m.catalogTask.observeField("early", "onCatalogsEarly")
    m.catalogTask.observeField("content", "onCatalogsLoaded")
    m.catalogTask.control = "RUN"
    if m.page = "home" and m.area = "page" and not overlayOpen()
        if hasRows
            m.hero.visible = true
            showHeroFor(getRowItem(m.homeRows, m.homeRows.rowItemFocused))
            focusPage()
        else
            Focus_Scene()
        end if
    end if
end sub

sub onSkeletonVisible()
    m.lastAct = "onSkeletonVisible"
    anim = m.top.findNode("skeletonPulse")
    if m.skeleton.visible then anim.control = "start" else anim.control = "stop"
end sub

sub Home_TakeTask(task as object)
    pt = CreateObject("roTimespan")
    m.lastAct = "Home_TakeTask"
    Home_TakeTask_Run(task)
    Perf_Log("Home_TakeTask", pt)
end sub

sub Home_TakeTask_Run(task as object)
    manifests = task.manifests
    catalogs = task.catalogs
    if manifests = invalid or manifests.Count() = 0
        if catalogs <> invalid then m.catalogs = catalogs
        return
    end if
    m.manifests = manifests
    if catalogs <> invalid then m.catalogs = catalogs
    names = {}
    for each entry in m.manifests
        names[entry.base] = entry.name
    end for
    m.serverNames = names
    if m.server <> invalid
        m.server.addonNames = names
        m.server.catalogs = m.catalogs
    end if
end sub

sub onCatalogsEarly(event as object)
    m.lastAct = "onCatalogsEarly"
    task = event.getRoSGNode()
    if m.catalogTask = invalid or not task.isSameNode(m.catalogTask) then return
    Home_TakeTask(task)
    data = task.early
    if type(data) <> "roAssociativeArray" or type(data.rows) <> "roArray" then return
    content = Home_Build(data.rows, St_Prefs(), Bool_Of(data.cols, false))
    if content = invalid or content.getChildCount() = 0 then return
    Home_Show(content)
end sub

sub onCatalogsLoaded(event as object)
    m.lastAct = "onCatalogsLoaded"
    pt = CreateObject("roTimespan")
    m.lastAct = "onCatalogsLoaded"
    onCatalogsLoaded_Run(event)
    Perf_Log("onCatalogsLoaded", pt)
end sub

sub onCatalogsLoaded_Run(event as object)
    task = event.getRoSGNode()
    if m.catalogTask = invalid or not task.isSameNode(m.catalogTask) then return
    task.unobserveField("content")
    task.unobserveField("early")
    Home_TakeTask(task)
    if task.manifests = invalid or task.manifests.Count() = 0
        m.manifests = []
        m.catalogs = []
        if task.catalogs <> invalid then m.catalogs = task.catalogs
    end if
    content = task.content
    m.skeleton.visible = false
    if content <> invalid and content.getChildCount() > 0
        Home_Show(content)
        Poster_Cache(m.homeRows.content)
    else
        m.homeRows.content = content
        m.homeRows.visible = false
        m.hero.visible = false
        showEmptyState(task.addonCount, task.failed)
        Launch_Done()
    end if
    if m.page = "library" then buildLibrary()
    Deep_Try()
end sub

function Home_RowKey(row as object) as string
    if row = invalid then return ""
    if Cw_IsRow(row) then return row.id
    if row.hasField("key") then return row.key
    return row.title
end function

function Home_RowSig(row as object) as string
    if row = invalid then return ""
    n = row.getChildCount()
    parts = [n.ToStr(), row.title]
    for i = 0 to n - 1
        if i > 5 then exit for
        c = row.getChild(i)
        if c.hasField("remote") then parts.Push(c.remote) else parts.Push(c.HDPosterUrl)
    end for
    return parts.Join("|")
end function

sub Poster_Localize(root as object)
    if root = invalid or m.posterMap = invalid then return
    for i = 0 to root.getChildCount() - 1
        row = root.getChild(i)
        for j = 0 to row.getChildCount() - 1
            item = row.getChild(j)
            local = m.posterMap[item.HDPosterUrl]
            if local <> invalid
                if not item.hasField("remote") then item.addFields({ remote: item.HDPosterUrl }) else item.remote = item.HDPosterUrl
                item.HDPosterUrl = local
            end if
        end for
    end for
end sub

sub Poster_Cache(root as object, center = 0 as integer)
    if root = invalid then return
    budget = m.budget
    if type(budget) <> "roAssociativeArray" then budget = DP_Budget(m.perfProfile)
    perRow = ToInt(budget.posterPerRow, 8)
    before = ToInt(budget.posterBefore, 0)
    after = ToInt(budget.posterAfter, 2)
    if Profile_MemTight()
        perRow = 5
        before = 0
        after = 1
    end if
    first = center - before
    if first < 0 then first = 0
    last = center + after
    if last > root.getChildCount() - 1 then last = root.getChildCount() - 1
    urls = []
    for i = center to last
        Poster_Urls(root.getChild(i), perRow, urls)
    end for
    for i = first to center - 1
        Poster_Urls(root.getChild(i), perRow, urls)
    end for
    m.posterCenter = center
    if urls.Count() = 0 then return
    Poster_Stop()
    m.posterTask = CreateObject("roSGNode", "PosterCacheTask")
    m.posterTask.urls = urls
    m.posterTask.slots = ToInt(budget.posterSlots, 2)
    m.posterTask.observeField("result", "onPosterCache")
    m.posterTask.control = "RUN"
end sub

sub Poster_Urls(row as dynamic, perRow as integer, urls as object)
    if row = invalid then return
    for j = 0 to row.getChildCount() - 1
        if j >= perRow then exit for
        u = row.getChild(j).HDPosterUrl
        if Left(u, 4) = "http" then urls.Push(u)
    end for
end sub

sub Poster_Follow(rows as object)
    if m.homeRows = invalid or not rows.isSameNode(m.homeRows) or rows.content = invalid then return
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 1 then return
    center = ToInt(m.posterCenter, 0)
    if Abs(focus[0] - center) < 3 then return
    Poster_Cache(rows.content, focus[0])
end sub

sub Poster_Stop()
    if m.posterTask = invalid then return
    m.posterTask.unobserveField("result")
    m.posterTask.cancel = true
    m.posterTask = invalid
end sub

sub onPosterCache(event as object)
    m.lastAct = "onPosterCache"
    task = event.getRoSGNode()
    if m.posterTask = invalid or not task.isSameNode(m.posterTask) then return
    task.unobserveField("result")
    m.posterTask = invalid
    found = task.result
    if type(found) <> "roAssociativeArray" then return
    if m.posterMap = invalid then m.posterMap = {}
    if m.posterOrder = invalid then m.posterOrder = []
    for each k in found
        if not m.posterMap.DoesExist(k) then m.posterOrder.Push(k)
        m.posterMap[k] = found[k]
    end for
    budget = m.budget
    if type(budget) <> "roAssociativeArray" then budget = DP_Budget(m.perfProfile)
    maxPosters = ToInt(budget.posterMap, 160)
    if maxPosters < 10 then maxPosters = 10
    while m.posterOrder.Count() > maxPosters
        old = m.posterOrder.Shift()
        if m.posterMap.DoesExist(old) then m.posterMap.Delete(old)
    end while
end sub

sub onUiWatch()
    now = m.uiClock.TotalMilliseconds()
    gap = now - ToInt(m.uiLast, now)
    m.uiLast = now
    if gap > 2000
        last = Str_Of(m.lastAct)
        Dbg_Log("stall " + gap.ToStr() + "ms after " + last)
        m.uiStalls = ToInt(m.uiStalls, 0) + 1
        if m.uiStalls = 3 and Perf_Mode() = "auto" and not Perf_Light()
            Perf_Learn()
            Dbg_Log("perf light on")
        end if
    end if
end sub

sub Home_KeepCw(content as object)
    if content = invalid then return
    for i = 0 to content.getChildCount() - 1
        if Cw_IsRow(content.getChild(i))
            m.cwHad = true
            return
        end if
    end for
    if not Bool_Of(St_Prefs().continueWatching, true) then return
    rows = Content_ContinueRows()
    if rows.Count() = 0
        old = m.homeRows.content
        if old <> invalid
            for i = 0 to old.getChildCount() - 1
                if Cw_IsRow(old.getChild(i)) then rows.Push(old.getChild(i).clone(true))
            end for
        end if
    end if
    if rows.Count() = 0
        if Bool_Of(m.cwHad, false) then Progress_Soon()
        return
    end if
    at = 0
    first = content.getChild(0)
    if first <> invalid and first.id = "herocar" then at = 1
    for i = rows.Count() - 1 to 0 step -1
        content.insertChild(rows[i], at)
    end for
    m.cwHad = true
    Progress_Soon()
end sub

sub Home_Show(content as object)
    pt = CreateObject("roTimespan")
    m.lastAct = "Home_Show"
    Home_Show_Run(content)
    prefs = St_Prefs()
    m.cwSig = Cw_Signature(St_ProgressView(), prefs)
    m.cwBuiltStyle = Str_Of(prefs.cwStyle)
    cwCount = 0
    root = m.homeRows.content
    if root <> invalid
        at = 0
        first = root.getChild(0)
        if first <> invalid and first.id = "herocar" then at = 1
        while root.getChildCount() > at + cwCount and Cw_IsRow(root.getChild(at + cwCount))
            cwCount = cwCount + 1
        end while
    end if
    m.cwRowCount = cwCount
    Perf_Log("Home_Show", pt)
end sub

sub Home_Show_Run(content as object)
    Launch_Done()
    Poster_Localize(content)
    content = Home_Decorate(content)
    Home_KeepCw(content)
    Live_HomeInsert(content)
    m.skeleton.visible = false
    m.emptyState.visible = false
    old = m.homeRows.content
    focused = m.homeRows.isInFocusChain()
    engaged = old <> invalid and old.getChildCount() > 0 and m.homeRows.visible
    if not engaged
        m.homeRows.content = content
        applyRowSizes(m.homeRows)
        m.homeRows.visible = true
        if m.page = "home"
            m.hero.visible = true
            showHeroFor(getRowItem(m.homeRows, [0, 0]))
        end if
        if m.area = "page" and not overlayOpen() then focusPage()
        return
    end if
    oldKeys = []
    for i = 0 to old.getChildCount() - 1
        oldKeys.Push(Home_RowKey(old.getChild(i)))
    end for
    newRows = []
    for i = 0 to content.getChildCount() - 1
        newRows.Push(content.getChild(i))
    end for
    prefix = oldKeys.Count() <= newRows.Count()
    if prefix
        for i = 0 to oldKeys.Count() - 1
            if oldKeys[i] <> Home_RowKey(newRows[i]) then prefix = false
        end for
    end if
    focus = m.homeRows.rowItemFocused
    focusKey = ""
    if type(focus) = "roArray" and focus.Count() > 0 and focus[0] < oldKeys.Count() then focusKey = oldKeys[focus[0]]
    if prefix
        for i = oldKeys.Count() to newRows.Count() - 1
            old.appendChild(newRows[i])
        end for
        focusRow = -1
        if type(focus) = "roArray" and focus.Count() > 0 and focused then focusRow = focus[0]
        for i = 0 to oldKeys.Count() - 1
            if i <> focusRow and Home_RowSig(old.getChild(i)) <> Home_RowSig(newRows[i]) then old.replaceChild(newRows[i], i)
        end for
        applyRowSizes(m.homeRows)
        Home_Refocus()
        return
    end if
    m.homeRows.content = content
    applyRowSizes(m.homeRows)
    target = 0
    for i = 0 to newRows.Count() - 1
        if Home_RowKey(newRows[i]) = focusKey then target = i
    end for
    m.homeRows.jumpToRowItem = [target, 0]
    if focused then m.homeRows.setFocus(true)
    Home_Refocus()
end sub

sub Home_Refocus()
    if m.page <> "home" or m.area <> "page" or overlayOpen() or m.settingsOpen then return
    if m.homeRows.isInFocusChain() then return
    focusPage()
end sub

sub scheduleExpand()
    if not m.expandEnabled then return
    if m.ui = invalid or m.page = "library" or m.page = "search" or m.page = "discover" then return
    if not m.ui.expandOn and not m.ui.expandTrailer then return
    m.expandTimer.duration = m.ui.expandDelay
    m.expandTimer.control = "stop"
    m.expandTimer.control = "start"
end sub

sub showEmptyState(addonCount as integer, failed as integer)
    if Live_HomeOnly() then return
    url = Net_ServerUrl()
    if addonCount = 0
        m.emptyTitle.text = L("Aún no tienes addons")
        body = L("Conecta tu celular al mismo wifi que el Roku, abre el navegador y entra a:") + chr(10) + url + chr(10) + chr(10)
        body = body + L("Desde ahí puedes agregar addons, importar colecciones y configurar todo.")
    else if failed >= addonCount
        m.emptyTitle.text = L("No se pudo conectar con tus addons")
        body = L("Ninguno de tus ") + addonCount.ToStr() + L(" addons respondió. Revisa que el Roku tenga internet y que las direcciones sean correctas.") + chr(10) + chr(10)
        body = body + L("Configuración desde el celular: ") + url
    else
        problems = []
        for each c in m.catalogs
            status = Str_Of(c.status)
            if status <> "" and status <> "ok" and problems.Count() < 4 then problems.Push(c.name + " (" + TypePlural(c.kind) + "): " + status)
        end for
        if problems.Count() > 0
            m.emptyTitle.text = L("Tus catálogos no cargaron")
            body = problems.Join(chr(10)) + chr(10) + chr(10)
        else
            m.emptyTitle.text = L("Tus addons no tienen catálogos visibles")
            body = L("Puede que todos los catálogos estén ocultos o que tus addons solo den enlaces. Agrega un addon de catálogos o revisa Ajustes > Catálogos.") + chr(10) + chr(10)
        end if
        body = body + L("Configuración desde el celular: ") + url
    end if
    m.emptyBody.text = body
    if url <> "" then m.emptyQr.uri = Net_QrUri(url)
    m.emptyState.visible = true
end sub

function overlayOpen() as boolean
    if m.ambient <> invalid and m.ambient.active and Router_IsMounted(m.ambient) then return true
    if m.sheet <> invalid and m.sheet.visible then return true
    if Shell_OverlayVisible(m.ratePanel, "RatePanel") then return true
    if m.updatePrompt <> invalid and m.updatePrompt.visible and Router_IsMounted(m.updatePrompt) then return true
    if Shell_OverlayVisible(m.auth, "AuthScreen") then return true
    if Shell_OverlayVisible(m.trackAuth, "TrackAuth") then return true
    if Shell_OverlayVisible(m.partyPanel, "PartyPanel") then return true
    if Shell_OverlayVisible(m.partyJoin, "PartyJoin") then return true
    if Player_IsOpen() then return true
    if Bool_Of(m.trailerOpen, false) and m.trailerPlayer <> invalid then return true
    if Shell_OverlayVisible(m.profiles, "ProfilePicker") then return true
    if m.streamsOpen then return true
    if m.stack.Count() > 0 then return true
    if m.detailsOpen then return true
    if Bool_Of(m.settingsOpen, false) and Shell_OverlayVisible(m.settings, "SettingsScreen") then return true
    return false
end function

sub focusCurrent()
    if Bool_Of(m.immersiveOn, false) then Hero_EndImmersive()
    if m.top.dialog <> invalid then return
    Shell_CleanupHidden()
    if m.ambient <> invalid and m.ambient.active and Router_IsMounted(m.ambient)
        m.ambient.setFocus(true)
        return
    end if
    if Shell_OverlayVisible(m.ratePanel, "RatePanel")
        m.ratePanel.setFocus(true)
        return
    end if
    if m.sheet <> invalid and m.sheet.visible
        m.sheet.setFocus(true)
    else if m.updatePrompt <> invalid and m.updatePrompt.visible and Router_IsMounted(m.updatePrompt)
        m.updatePrompt.setFocus(true)
    else if Shell_OverlayVisible(m.auth, "AuthScreen")
        m.auth.setFocus(true)
    else if Shell_OverlayVisible(m.trackAuth, "TrackAuth")
        m.trackAuth.setFocus(true)
    else if Shell_OverlayVisible(m.partyPanel, "PartyPanel")
        m.partyPanel.setFocus(true)
    else if Shell_OverlayVisible(m.partyJoin, "PartyJoin")
        m.partyJoin.setFocus(true)
    else if Bool_Of(m.trailerOpen, false) and m.trailerPlayer <> invalid
        m.trailerPlayer.setFocus(true)
    else if Player_IsOpen()
        m.player.setFocus(true)
    else if m.streamsOpen and m.streamsScreen <> invalid
        m.streamsScreen.setFocus(true)
    else if Shell_OverlayVisible(m.pinPad, "ProfilePin")
        m.pinPad.setFocus(true)
    else if Shell_OverlayVisible(m.profiles, "ProfilePicker")
        m.profiles.setFocus(true)
    else if m.stack.Count() > 0 and m.list <> invalid
        m.list.setFocus(true)
    else if Bool_Of(m.settingsOpen, false) and Shell_OverlayVisible(m.settings, "SettingsScreen")
        m.settings.setFocus(true)
    else if m.detailsOpen and m.details <> invalid and not m.details.visible and m.ctx <> invalid and Bool_Of(m.ctx.direct, false)
        closeDetails(true)
    else if m.detailsOpen and m.details <> invalid
        m.details.setFocus(true)
    else if m.area = "nav"
        m.nav.setFocus(true)
    else
        focusPage()
    end if
    Hero_RestoreIfNeeded()
end sub

sub Toast_Show(text as string)
    m.toast.text = text
end sub

sub focusNav()
    hideExpanded()
    m.area = "nav"
    m.nav.setFocus(true)
end sub

sub onNavLeave()
    m.lastAct = "onNavLeave"
    if m.settingsOpen and Shell_OverlayVisible(m.settings, "SettingsScreen")
        m.settings.setFocus(true)
        return
    end if
    m.area = "page"
    focusPage()
end sub

sub onSettingsLeave()
    m.lastAct = "onSettingsLeave"
    m.nav.setFocus(true)
end sub

sub Shell_OpenSettings()
    Settings_Ensure()
    if not Shell_IsReal(m.settings, "SettingsScreen") or not Router_IsMounted(m.settings)
        Dbg_Log("shell settings unavailable")
        return
    end if
    openSettings()
end sub

sub onNavChosen()
    m.lastAct = "onNavChosen"
    choice = m.nav.chosen
    if m.settingsOpen and choice <> "settings"
        m.settingsOpen = false
        if Shell_IsReal(m.settings, "SettingsScreen") then m.settings.visible = false
        Settings_Unload()
    end if
    if choice = "profile"
        showProfiles()
    else if choice = "settings"
        Shell_OpenSettings()
    else
        m.area = "page"
        Shell_ShowPage(choice)
    end if
end sub

function getRowItem(rows as object, cell as dynamic) as dynamic
    if type(cell) <> "roArray" or cell.Count() < 2 then return invalid
    root = rows.content
    if root = invalid then return invalid
    row = root.getChild(cell[0])
    if row = invalid then return invalid
    return row.getChild(cell[1])
end function

sub onRowsMove(event as object)
    m.lastAct = "onRowsMove"
    if m.gifArt = invalid then return
    if m.gifLayer = invalid or m.gifUrl = "" then return
    if not m.gifLayer.visible and m.gifUrl = "" then return
    rows = event.getRoSGNode()
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 1 then return
    if Abs(event.getData() - focus[0]) > 0.02 then Gif_Hide()
end sub

sub onRowFocused(event as object)
    m.lastAct = "onRowFocused"
    Ambient_Poke()
    Gif_Hide()
    if m.gifsEnabled and m.gifTimer <> invalid and m.global.gifCard <> invalid then m.gifTimer.control = "start"
    hideExpanded()
    scheduleExpand()
    rows = event.getRoSGNode()
    if rows.isSameNode(m.searchRows) then return
    m.heroRows = rows
    if m.heroDelay = invalid
        m.heroDelay = CreateObject("roSGNode", "Timer")
        m.heroDelay.repeat = false
        m.heroDelay.duration = 0.2
        m.heroDelay.observeField("fire", "onHeroDelay")
        showHeroFor(getRowItem(rows, rows.rowItemFocused))
        Hero_Prefetch(rows)
        return
    end if
    m.heroDelay.control = "stop"
    m.heroDelay.control = "start"
end sub

sub onHeroDelay()
    m.lastAct = "onHeroDelay"
    rows = m.heroRows
    if rows = invalid then return
    showHeroFor(getRowItem(rows, rows.rowItemFocused))
    if m.area = "page"
        if Profile_MemTight()
            Profile_TrimMemory()
        else
            Hero_Prefetch(rows)
            Poster_Follow(rows)
        end if
    end if
end sub

sub Hero_Prefetch(rows as object)
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 2 or rows.content = invalid then return
    if Profile_MemTight() then return
    items = []
    row = rows.content.getChild(focus[0])
    if row <> invalid
        for each offset in [1, 2, -1]
            item = row.getChild(focus[1] + offset)
            if item <> invalid then items.Push(item)
        end for
    end if
    below = rows.content.getChild(focus[0] + 1)
    if below <> invalid and below.getChildCount() > 0 then items.Push(below.getChild(0))
    budget = m.budget
    if type(budget) <> "roAssociativeArray" then budget = DP_Budget(m.perfProfile)
    maxItems = ToInt(budget.prefetchMax, 2)
    if maxItems < 1 then maxItems = 1
    while items.Count() > maxItems
        items.Pop()
    end while
    preload = []
    queue = []
    for each item in items
        if item.itemType <> "folder" and item.itemType <> "seeall" and item.hasField("metaId")
            meta = m.metaCache[item.metaId]
            d = heroData(item, meta)
            if d.background <> "" then preload.Push({ kind: "bg", url: d.background })
            if d.logo <> "" then preload.Push({ kind: "logo", url: d.logo })
            if meta = invalid and item.metaId <> "" then queue.Push(item)
        else if item.itemType = "folder" and Str_Of(item.background) <> ""
            preload.Push({ kind: "bg", url: item.background })
        end if
    end for
    m.hero.preload = preload
    m.prefetchQueue = queue
    if m.prefetchTask = invalid then Prefetch_Next()
end sub

sub Prefetch_Next()
    m.prefetchTask = invalid
    if type(m.prefetchQueue) <> "roArray" then return
    while m.prefetchQueue.Count() > 0
        item = m.prefetchQueue.Shift()
        if m.metaCache[item.metaId] = invalid and m.manifests.Count() > 0
            task = CreateObject("roSGNode", "MetaTask")
            task.manifests = m.manifests
            task.kind = item.itemType
            task.metaId = item.metaId
            task.observeField("meta", "onPrefetchMeta")
            task.control = "RUN"
            m.prefetchTask = task
            return
        end if
    end while
end sub

sub onPrefetchMeta(event as object)
    m.lastAct = "onPrefetchMeta"
    task = event.getRoSGNode()
    meta = task.meta
    if meta <> invalid
        cacheMeta(task.metaId, meta)
        if m.heroItem <> invalid and m.heroItem.metaId = task.metaId then m.hero.data = heroData(m.heroItem, meta)
    end if
    Prefetch_Next()
end sub

sub onRowSelected(event as object)
    m.lastAct = "onRowSelected"
    if m.busy then return
    rows = event.getRoSGNode()
    if rows.isSameNode(m.searchRows) and Str_Of(m.lastQuery) <> "" then St_AddSearch(m.lastQuery)
    item = getRowItem(rows, rows.rowItemSelected)
    if item = invalid then return
    if item.itemType = "seeall"
        try
            Grid_SeeAll(item)
        catch e
            Grid_Error(e)
        end try
        return
    end if
    if Cloud_IsItem(item)
        Cloud_Open()
        return
    end if
    if item.hasField("channelKey") then Live_Ensure()
    if Live_Select(item) then return
    if item.itemType = "folder"
        openFolder(item)
        return
    end if
    focus = rows.rowItemSelected
    row = invalid
    if type(focus) = "roArray" and rows.content <> invalid then row = rows.content.getChild(focus[0])
    if Cw_IsRow(row)
        Cw_Select(item)
        return
    end if
    openDetails(item)
end sub

sub Cw_Select(item as object)
    mode = Str_Of(St_Pref("cwOpen"))
    upcoming = item.hasField("released") and Cw_Upcoming(Str_Of(item.released), Cw_Today())
    if mode = "details" or (mode = "upcoming" and upcoming)
        openDetails(item)
        return
    end if
    Continue_Play(item, "play")
end sub

sub onTrackPush()
    m.lastAct = "onTrackPush"
    if m.trackPushTimer = invalid
        m.trackPushTimer = CreateObject("roSGNode", "Timer")
        m.trackPushTimer.repeat = false
        m.trackPushTimer.duration = 3
        m.trackPushTimer.observeField("fire", "onTrackPushRun")
    end if
    m.trackPushTimer.control = "stop"
    m.trackPushTimer.control = "start"
end sub

sub onTrackPushRun()
    m.lastAct = "onTrackPushRun"
    task = CreateObject("roSGNode", "AccountTask")
    task.mode = "watchPush"
    task.control = "RUN"
    m.trackPushTask = task
end sub

sub Continue_Play(item as object, action as string)
    openDetails(item)
    if m.details <> invalid then m.details.visible = false
    m.ctx.direct = true
    if action = "play" and item.hasField("cwNext") and Str_Of(item.videoId) <> "" then m.ctx.cwPick = { videoId: Str_Of(item.videoId), nextUp: item.cwNext, at: ToInt(item.cwAt, 0) }
    runDetailAction(action)
end sub

sub openFolder(item as object)
    if not item.hasField("folder") then return
    m.folderGrid = false
    Folder_Load(item.title, item.folder)
end sub

sub Folder_Load(title as string, folder as object)
    hideExpanded()
    showBusy(L("Cargando..."))
    m.folderTitle = title
    task = CreateObject("roSGNode", "CatalogTask")
    task.baseManifests = m.manifests
    task.folder = folder
    task.observeField("content", "onFolderLoaded")
    task.control = "RUN"
    m.folderTask = task
end sub

sub onFolderLoaded(event as object)
    m.lastAct = "onFolderLoaded"
    task = event.getRoSGNode()
    if m.folderTask = invalid or not task.isSameNode(m.folderTask) then return
    task.unobserveField("content")
    m.folderTask = invalid
    hideBusy()
    grid = Bool_Of(m.folderGrid, false)
    m.folderGrid = false
    root = task.content
    fails = task.folderFails
    detail = ""
    if type(fails) = "roArray" and fails.Count() > 0 then detail = fails.Join(chr(10))
    if root = invalid or root.getChildCount() = 0
        text = L("Esta carpeta no tiene catálogos de tus addons instalados.")
        if detail <> "" then text = L("No se pudo cargar:") + chr(10) + detail
        showMessage(m.folderTitle, text)
        return
    end if
    if detail <> "" then Toast_Show(L("No se pudo cargar:") + " " + fails.Join(", "))
    try
        m.libraryRows.content = invalid
        m.libraryGrid = grid
        Grid_Layout()
        m.libraryRows.content = root
        applyRowSizes(m.libraryRows)
        m.area = "page"
        Shell_ShowPage("folder")
    catch e
        Grid_Error(e)
    end try
end sub

sub Grid_Error(e as object)
    hideBusy()
    where = ""
    if type(e.backtrace) = "roArray" and e.backtrace.Count() > 0
        last = e.backtrace[e.backtrace.Count() - 1]
        if type(last) = "roAssociativeArray" then where = Str_Of(last.function) + " · " + Str_Any(last.line_number)
    end if
    showMessage(L("Ver todo"), Str_Of(e.message) + chr(10) + where)
end sub

sub showHeroFor(item as dynamic)
    if item = invalid then return
    m.heroNeedsReload = false
    Home_HeroState()
    if item.itemType = "seeall" then return
    if item.itemType = "folder"
        m.heroItem = item
        m.heroTimer.control = "stop"
        hide = item.hasField("hideTitle") and item.hideTitle = true
        title = item.title
        line = item.metaLine
        if hide
            title = ""
            line = ""
        end if
        logo = ""
        if item.hasField("logo") then logo = item.logo
        desc = ""
        if item.hasField("heroDescription") then desc = Str_Of(item.heroDescription)
        bg = Str_Of(item.background)
        if item.hasField("remote") then bg = Art_Uncache(bg, Str_Of(item.remote))
        m.hero.data = { title: title, logo: logo, background: bg, rating: "", metaLine: line, description: desc }
        video = ""
        if item.hasField("heroVideo") then video = item.heroVideo
        hasGif = item.hasField("gif") and item.gif <> ""
        if video <> "" and not hasGif and m.page = "home"
            m.heroTrailerOn = true
            m.hero.trailer = { url: video }
        else if Bool_Of(m.heroTrailerOn, false)
            m.heroTrailerOn = false
            m.hero.trailer = {}
        end if
        return
    end if
    if Bool_Of(m.heroTrailerOn, false)
        if m.cardItem = invalid or not m.cardItem.isSameNode(item)
            m.heroTrailerOn = false
            m.hero.trailer = {}
        end if
    end if
    m.heroItem = item
    cached = m.metaCache[item.metaId]
    d = heroData(item, cached)
    if cached = invalid
        if m.logoCache = invalid then m.logoCache = {}
        quick = m.logoCache[item.metaId]
        if quick <> invalid and quick <> ""
            d.logo = quick
        else if quick = invalid
            d.logoPending = true
            Logo_Start(item)
        end if
    end if
    m.hero.data = d
    m.heroTimer.control = "stop"
    if m.metaCache[item.metaId] = invalid then m.heroTimer.control = "start"
end sub

function heroData(item as object, meta as dynamic) as object
    logo = item.logo
    background = Str_Of(item.background)
    remoteBg = ""
    if item.hasField("remote") then remoteBg = Str_Of(item.remote)
    if meta <> invalid
        if Str_Of(meta.background) <> "" and (background = "" or Art_IsLocal(background)) then background = Str_Of(meta.background)
    end if
    background = Art_HeroBg(background, remoteBg, Str_Of(item.HDPosterUrl), Str_Of(item.metaId))
    rating = item.rating
    metaLine = item.metaLine
    description = item.description
    title = item.title
    if Left(item.metaId, 2) = "tt" and logo = "" then logo = Img_Logo(item.metaId)
    if meta <> invalid
        if Str_Of(meta.logo) <> "" then logo = meta.logo
        if rating = "" then rating = Str_Of(meta.imdbRating)
        if description = "" or item.videoId <> "" then description = Str_OneLine(meta.description)
        if title = "" then title = Str_Of(meta.name)
        line = Meta_Line(item.itemType, meta)
        if item.videoId = "" and Len(line) > Len(metaLine) then metaLine = line
    end if
    if m.logoCache <> invalid and Str_Of(m.logoCache[item.metaId]) <> "" then logo = m.logoCache[item.metaId]
    if item.videoId <> "" and item.episodeLabel <> "" then metaLine = item.metaLine
    if item.hasField("badge") and item.badge <> "" then metaLine = Cw_HeroLine(item, meta)
    if not Bool_Of(St_Pref("homeRatings"), true) then rating = ""
    return { title: title, logo: Img_Sized(Str_Of(logo), DP_ImageSize("logo", m.perfProfile)), background: Img_Sized(Str_Of(background), DP_ImageSize("background", m.perfProfile)), rating: rating, metaLine: metaLine, description: description }
end function

function Cw_HeroLine(item as object, meta as dynamic) as string
    parts = []
    episode = [item.kicker, item.subtitle]
    if item.subtitle = "" then episode = [item.kicker]
    first = episode.Join("  ·  ").Trim()
    if item.kicker = "" then first = TypeLabel(item.itemType)
    parts.Push(first)
    if meta <> invalid
        if type(meta.genres) = "roArray" and meta.genres.Count() > 0 and IsStr(meta.genres[0]) then parts.Push(meta.genres[0])
        year = Str_Of(meta.releaseInfo)
        if Len(year) >= 4 then parts.Push(Left(year, 4))
    end if
    parts.Push(UCase(item.badge))
    return parts.Join("  ·  ")
end function

function Meta_Line(kind as string, meta as object, full = false as boolean) as string
    parts = [TypeLabel(kind)]
    year = Str_Of(meta.releaseInfo)
    if full and LCase(kind) = "movie"
        day = CreateObject("roRegex", "^(\d{4}-\d{2}-\d{2})", "").Match(Str_Of(meta.released).Trim())
        if day.Count() > 1 then year = Fmt_Date(day[1])
    end if
    if year <> "" then parts.Push(year)
    if type(meta.genres) = "roArray" and meta.genres.Count() > 0 then parts.Push(meta.genres.Join(", "))
    runtime = Str_Of(meta.runtime)
    if runtime <> "" then parts.Push(runtime)
    return parts.Join("  ·  ")
end function

sub onHeroTimer()
    m.lastAct = "onHeroTimer"
    item = m.heroItem
    if item = invalid or item.itemType = "folder" then return
    if m.metaCache[item.metaId] <> invalid then return
    if m.prefetchTask <> invalid and m.prefetchTask.metaId = item.metaId then return
    if m.manifests.Count() = 0
        m.hero.data = heroData(item, invalid)
        return
    end if
    m.heroTask = CreateObject("roSGNode", "MetaTask")
    m.heroTask.manifests = m.manifests
    m.heroTask.kind = item.itemType
    m.heroTask.metaId = item.metaId
    m.heroTask.observeField("meta", "onHeroMeta")
    m.heroTask.control = "RUN"
end sub

sub onHeroMeta(event as object)
    m.lastAct = "onHeroMeta"
    task = event.getRoSGNode()
    meta = task.meta
    if meta = invalid
        if m.heroItem <> invalid and m.heroItem.metaId = task.metaId then m.hero.data = heroData(m.heroItem, invalid)
        return
    end if
    cacheMeta(task.metaId, meta)
    if m.heroItem <> invalid and m.heroItem.metaId = task.metaId
        m.hero.data = heroData(m.heroItem, meta)
    end if
end sub

sub cacheMeta(id as string, meta as object)
    budget = m.budget
    if type(budget) <> "roAssociativeArray" then budget = DP_Budget(m.perfProfile)
    maxMeta = ToInt(budget.metaCache, 80)
    if maxMeta < 10 then maxMeta = 10
    if m.metaCacheCount > maxMeta
        m.metaCache = {}
        m.metaCacheCount = 0
    end if
    if m.metaCache[id] = invalid then m.metaCacheCount = m.metaCacheCount + 1
    m.metaCache[id] = meta
end sub

sub showBusy(text as string)
    m.busy = true
    m.loadingText.text = text
    m.loadingHint.visible = true
    m.loading.visible = true
    m.spinner.control = "start"
end sub

sub hideBusy()
    m.busy = false
    m.loading.visible = false
    m.spinner.control = "stop"
end sub

sub cancelBusy()
    m.cloudTask = invalid
    m.folderTask = invalid
    m.metaTask = invalid
    m.streamTask = invalid
    m.importTask = invalid
    m.autoPlay = false
    m.autoTimer.control = "stop"
    if m.ctx <> invalid and m.ctx.DoesExist("decided") then m.ctx.decided = true
    if Player_IsOpen() and m.playerVideo <> invalid and m.playerVideo.state <> "playing" and m.playerVideo.state <> "paused"
        hideBusy()
        closePlayer(false)
        return
    end if
    m.searchFocus = "keyboard"
    m.searchRoot = CreateObject("roSGNode", "ContentNode")
    hideBusy()
    focusCurrent()
end sub

sub onMemWarning()
    Dbg_Log("memory warning" + Dbg_Mem())
    if m.memWarnClock = invalid then m.memWarnClock = CreateObject("roTimespan")
    if m.memWarnAt <> invalid and m.memWarnClock.TotalMilliseconds() - m.memWarnAt < 2000 then return
    m.memWarnAt = m.memWarnClock.TotalMilliseconds()
    Poster_Stop()
    if m.heroTimer <> invalid then m.heroTimer.control = "stop"
    if m.expandTimer <> invalid then m.expandTimer.control = "stop"
    if m.searchTimer <> invalid then m.searchTimer.control = "stop"
    if m.heroTask <> invalid
        try
            m.heroTask.unobserveField("meta")
            m.heroTask.control = "STOP"
        catch e
        end try
        m.heroTask = invalid
    end if
    if m.logoTask <> invalid
        try
            m.logoTask.unobserveField("logo")
            m.logoTask.control = "STOP"
        catch e
        end try
        m.logoTask = invalid
    end if
    if m.prefetchTask <> invalid
        try
            m.prefetchTask.unobserveField("meta")
            m.prefetchTask.control = "STOP"
        catch e
        end try
        m.prefetchTask = invalid
    end if
    m.prefetchQueue = []
    if m.cardTask <> invalid
        try
            m.cardTask.unobserveField("result")
            m.cardTask.control = "STOP"
        catch e
        end try
        m.cardTask = invalid
    end if
    if m.hero <> invalid then m.hero.preload = []
    hideExpanded()
    Gif_Hide()
    m.gifUrl = ""
    if m.global.hasField("gifUrl") then m.global.gifUrl = ""
    if m.global.hasField("gifCard") then m.global.gifCard = invalid
    m.metaCache = {}
    m.metaCacheCount = 0
    m.logoCache = {}
    m.posterMap = {}
    m.posterOrder = []
    Shell_CleanupHidden()
    if m.player <> invalid and Bool_Of(m.playerCleanupPending, false) and not Player_IsOpen() then Player_Unload()
    Memory_TrimHidden()
    if m.perfProfile <> "low"
        m.perfProfile = "low"
        m.budget = DP_Budget("low")
        m.expandEnabled = false
        m.gifsEnabled = false
        if m.global.hasField("perfProfile") then m.global.perfProfile = "low"
        Profile_Persist("low")
        Gif_Hide()
    end if
    Dbg_Log("memory released" + Dbg_Mem() + " profile=" + Str_Of(m.perfProfile))
end sub

sub Launch_Done()
    if Bool_Of(m.launchDone, false) then return
    m.launchDone = true
    m.top.signalBeacon("AppLaunchComplete")
end sub

sub onDeepLink()
    m.lastAct = "onDeepLink"
    info = m.top.deepLink
    if type(info) <> "roAssociativeArray" or Str_Any(info.contentId) = "" then return
    m.pendingDeep = info
    Deep_Try()
end sub

sub Deep_Try()
    d = m.pendingDeep
    if d = invalid then return
    if Shell_OverlayVisible(m.profiles, "ProfilePicker") or Shell_OverlayVisible(m.auth, "AuthScreen") or Shell_OverlayVisible(m.pinPad, "ProfilePin") or not Bool_Of(m.homeLoaded, false) then return
    m.pendingDeep = invalid
    id = Str_Any(d.contentId).Trim()
    mt = LCase(Str_Any(d.mediaType))
    base = id
    parts = id.Split(":")
    if parts.Count() >= 3 and Left(id, 2) = "tt" then base = parts[0]
    kind = "movie"
    if mt = "series" or mt = "season" or mt = "episode" or base <> id then kind = "series"
    if Player_IsOpen() then closePlayer(true)
    item = CreateObject("roSGNode", "ContentNode")
    item.title = ""
    item.addFields({ itemType: kind, metaId: base, videoId: "", background: "", metaLine: "", episodeLabel: "", progress: 0.0, logo: "", rating: "", fallback: "", portrait: "" })
    closeDetails(false)
    openDetails(item)
end sub

sub onExternalInput()
    m.lastAct = "onExternalInput"
    info = m.top.externalInput
    if info = invalid then return
    if not St_AddAddon(info.addon_url) then return
    reloadWhenIdle()
end sub

sub reloadWhenIdle()
    if not overlayOpen() and not m.busy
        loadHome()
    else
        m.needsReload = true
        if m.stack.Count() > 0 and not Player_IsOpen() then renderMenu(m.stack.Peek().focus)
    end if
end sub

sub onServerChanged()
    m.lastAct = "onServerChanged"
    Store_RefreshIndex()
    what = m.server.changed
    if what = "search"
        if Player_IsOpen() then return
        m.stack.Clear()
        if m.list <> invalid then m.list.visible = false
        closeDetails(false)
        m.profiles.visible = false
        Profile_Unload()
        m.area = "page"
        Shell_ShowPage("search")
        Keyboard_Ensure()
        if m.keyboard <> invalid then m.keyboard.text = m.server.searchQuery
        runSearch(m.server.searchQuery)
        St_AddSearch(m.server.searchQuery)
        m.searchFocus = "results"
        return
    end if
    if what = "nuvioLogin"
        if m.auth.visible
            Auth_Approved()
            return
        end if
        Toast_Show(L("Sesión iniciada. Sincronizando con Nuvio..."))
        m.syncToast = true
        startQuietSync(true)
        return
    end if
    if what = "iptv"
        if m.livePage <> invalid then m.livePage.reload = true
        if m.settingsOpen then refreshSettings()
        return
    end if
    if what = "theme"
        applyTheme()
        if Bool_Of(m.settingsOpen, false) then refreshSettings()
        if m.stack.Count() > 0 and not Player_IsOpen() then renderMenu(m.stack.Peek().focus)
        return
    end if
    reloadWhenIdle()
end sub

sub showKeyboard(kind as string, title as string, text as string, data as object)
    m.kbKind = kind
    m.kbData = data
    dlg = CreateObject("roSGNode", "StandardKeyboardDialog")
    dlg.title = title
    dlg.buttons = [L("Aceptar"), L("Cancelar")]
    dlg.observeFieldScoped("buttonSelected", "onKeyboardButton")
    dlg.observeFieldScoped("wasClosed", "onDialogClosed")
    Gif_Hide()
    m.top.dialog = dlg
    dlg.text = text
    editBox = dlg.textEditBox
    if editBox <> invalid
        editBox.maxTextLength = 600
        editBox.cursorPosition = Len(text)
    end if
end sub

sub onKeyboardButton()
    m.lastAct = "onKeyboardButton"
    dlg = m.top.dialog
    if dlg = invalid then return
    choice = dlg.buttonSelected
    text = Kb_Text(dlg)
    dlg.close = true
    if choice <> 0 then return
    if text = "" and m.kbKind <> "regex" and m.kbKind <> "customPoster" and m.kbKind <> "integKey" and m.kbKind <> "srvPass" and m.kbKind <> "debKey" and m.kbKind <> "cloudSearch" then return
    handleKeyboard(m.kbKind, text, m.kbData)
end sub

sub showMessage(title as string, text as string)
    hideBusy()
    Sheet_Open({ title: title, subtitle: text, items: [{ id: "ok", label: L("Aceptar") }] }, "message", invalid)
end sub

sub onMessageButton()
    if m.top.dialog <> invalid then m.top.dialog.close = true
    if Bool_Of(m.exitAfterDialog, false) then m.top.exitApp = true
end sub

sub onDialogClosed(event as object)
    m.lastAct = "onDialogClosed"
    closed = event.getRoSGNode()
    current = m.top.dialog
    if current <> invalid and not current.isSameNode(closed) then return
    m.top.dialog = invalid
    focusCurrent()
end sub

sub startImport(source as string)
    showBusy(L("Importando colección..."))
    m.importTask = CreateObject("roSGNode", "ImportTask")
    m.importTask.source = source
    m.importTask.observeField("added", "onImportDone")
    m.importTask.control = "RUN"
end sub

sub onImportDone(event as object)
    m.lastAct = "onImportDone"
    task = event.getRoSGNode()
    if m.importTask = invalid or not task.isSameNode(m.importTask) then return
    m.importTask = invalid
    hideBusy()
    added = task.added
    if added > 0
        m.needsReload = true
        if m.stack.Count() > 0 then renderMenu(m.stack.Peek().focus)
        countText = added.ToStr() + " addons"
        if added = 1 then countText = "1 addon"
        showMessage(L("Colección importada"), L("Se agregó ") + countText + L(". Los catálogos se recargan al volver al inicio."))
    else
        showMessage(L("Sin cambios"), L("No se encontraron addons nuevos en esa colección. Revisa que la dirección del .json sea correcta."))
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if press then m.lastAct = "key " + key + " " + Str_Of(m.page) + "/" + Str_Of(m.area)
    Ambient_Poke()
    if m.ambient <> invalid and m.ambient.active
        if press then Ambient_Close()
        return true
    end if
    if Bool_Of(m.immersiveOn, false)
        if press then Hero_EndImmersive()
        return true
    end if
    if not press then return false
    if key = "options" and m.global.passStar
        m.global.passStar = false
        return false
    end if
    if key = "options" and m.livePage <> invalid and Bool_Of(m.liveWatchOn, false) and m.livePage.visible and not Bool_Of(m.settingsOpen, false) and m.top.dialog = invalid and not m.pinPad.visible and not overlayOpen()
        data = m.livePage.callFunc("Live_OptionsData", invalid)
        if type(data) = "roAssociativeArray" then Live_OptionsSheet(data)
        return true
    end if
    if m.livePage <> invalid and Bool_Of(m.liveWatchOn, false) and m.livePage.visible and not Bool_Of(m.settingsOpen, false) and m.top.dialog = invalid and not m.pinPad.visible and not overlayOpen() and not m.livePage.isInFocusChain()
        m.livePage.setFocus(true)
        return true
    end if
    if m.busy
        if key = "back" then cancelBusy()
        return true
    end if
    if key = "back" and Shell_OverlayVisible(m.profiles, "ProfilePicker") and Bool_Of(m.homeLoaded, false)
        m.profiles.visible = false
        Profile_Unload()
        focusCurrent()
        return true
    end if
    if overlayOpen() then return false
    if m.area = "nav"
        if key = "back" and m.page <> "home"
            m.area = "page"
            Shell_ShowPage("home")
            return true
        end if
        if key = "options"
            Shell_OpenSettings()
            return true
        end if
        return false
    end if
    if key = "options"
        Options_Open()
        return true
    end if
    if m.page = "search" then return searchKey(key)
    if m.page = "discover" then return Disc_Key(key)
    if m.page = "folder" and key = "back"
        m.area = "page"
        Shell_ShowPage("home")
        return true
    end if
    if key = "left" or key = "back"
        focusNav()
        return true
    end if
    return false
end function

function activeRows() as dynamic
    if m.page = "home" then return m.homeRows
    if m.page = "library" or m.page = "folder" then return m.libraryRows
    if m.page = "search" then return m.searchRows
    if m.page = "discover" then return m.discoverRows
    return invalid
end function

sub onFocusCard()
    m.lastAct = "onFocusCard"
    if Bool_Of(m.immersiveOn, false) then return
    hideExpanded()
    if m.ui = invalid or m.page = "library" or m.page = "search" or m.page = "discover" then return
    if not m.ui.expandOn and not m.ui.expandTrailer then return
    m.expandTimer.duration = m.ui.expandDelay
    m.expandTimer.control = "start"
end sub

sub hideExpanded()
    m.expandTimer.control = "stop"
    m.cardTask = invalid
    m.cardItem = invalid
    if Bool_Of(m.heroTrailerOn, false)
        m.heroTrailerOn = false
        m.hero.trailer = {}
    end if
    if Bool_Of(m.immersiveOn, false) then Rows_Restore()
    if m.expanded <> invalid
        if m.expanded.open then m.expanded.open = false
        Expanded_Unload()
    end if
    if m.expandRows <> invalid
        m.expandRows.focusBitmapBlendColor = "0xFFFFFFFF"
        m.expandRows = invalid
    end if
end sub

sub onExpandTimer()
    m.lastAct = "onExpandTimer"
    if not m.expandEnabled then return
    if m.perfProfile = "low" then return
    if m.busy or m.area <> "page" or overlayOpen() then return
    rows = activeRows()
    if rows = invalid or not rows.isInFocusChain() then return
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 2 or rows.content = invalid then return
    item = getRowItem(rows, focus)
    if item = invalid then return
    if item.hasField("heroCard") then return
    if item.itemType = "folder" or item.itemType = "seeall" or m.page = "library" or m.page = "search" or m.page = "discover" then return
    if focus[0] >= 0 and focus[0] < rows.content.getChildCount()
        row = rows.content.getChild(focus[0])
        if Cw_IsRow(row) then return
    end if
    meta = m.metaCache[item.metaId]
    m.cardItem = item
    expand = m.ui.expandOn and not (m.page = "home" and Home_Grid()) and not (m.page = "folder" and Bool_Of(m.libraryGrid, false))
    heroOk = m.page <> "home" or Home_Mode() = "modern"
    m.trailerToHero = heroOk and (m.ui.trailerTarget <> "card" or not expand)
    if expand then openExpanded(rows, item, meta)
    if m.ui.expandTrailer and (m.trailerToHero or expand) then startCardTrailer(item, meta)
end sub

sub openExpanded(rows as object, item as object, meta as dynamic)
    rect = Rows_FocusRect(rows)
    if rect = invalid then return
    Expanded_Ensure()
    if m.expanded = invalid then return
    h = rect.h
    toW = Int(rect.w * 2.66)
    x = rect.x
    if x + toW > 1880 then x = 1880 - toW
    hd = heroData(item, meta)
    background = hd.background
    if background = "" and Left(item.metaId, 2) = "tt" then background = Img_Background(item.metaId)
    parent = item.getParent()
    if m.global.hasField("expandRow") then m.global.setField("expandRow", parent)
    idx = -1
    if item.hasField("idx")
        idx = item.idx
    else if parent <> invalid
        for i = 0 to parent.getChildCount() - 1
            if parent.getChild(i).isSameNode(item) then idx = i
        end for
    end if
    if m.global.hasField("expandIndex") then m.global.setField("expandIndex", idx)
    m.expanded.data = { x: x, y: rect.y, h: h, fromW: rect.w, toW: toW, background: background, logo: Logo_Local(Img_Sized(Str_Of(hd.logo), DP_ImageSize("logo", m.perfProfile))), title: hd.title }
    m.expanded.open = true
    m.expandRows = rows
    rows.focusBitmapBlendColor = "0xFFFFFF00"
end sub

function Rows_FocusRect(rows as object) as dynamic
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 2 then return invalid
    row = focus[0]
    size = Arr_At(rows.rowItemSize, row)
    if type(size) <> "roArray" or size.Count() < 2 then return invalid
    offset = Arr_At(rows.rowLabelOffset, row)
    gap = 0
    if type(offset) = "roArray" and offset.Count() > 1 then gap = offset[1]
    shift = Arr_At(rows.focusXOffset, row)
    if shift = invalid then shift = 0
    x = 0
    y = 0
    node = rows
    while node <> invalid
        t = node.translation
        if type(t) = "roArray" and t.Count() > 1
            x = x + t[0]
            y = y + t[1]
        end if
        node = node.getParent()
    end while
    return { x: x + shift, y: y + Rows_LabelHeight(rows) + gap, w: size[0], h: size[1] }
end function

function Arr_At(list as dynamic, index as integer) as dynamic
    if type(list) <> "roArray" or list.Count() = 0 then return invalid
    if index >= list.Count() then index = list.Count() - 1
    if index < 0 then index = 0
    return list[index]
end function

function Rows_LabelHeight(rows as object) as integer
    if m.rowLabelH <> invalid then return m.rowLabelH
    h = 36
    probe = CreateObject("roSGNode", "Label")
    if rows.rowLabelFont <> invalid then probe.font = rows.rowLabelFont
    probe.text = "Ág"
    r = probe.boundingRect()
    if r <> invalid and r.height > 10 and r.height < 90 then h = Int(r.height)
    m.rowLabelH = h
    return h
end function

sub startCardTrailer(item as object, meta as dynamic)
    imdb = ""
    if Left(item.metaId, 2) = "tt" then imdb = item.metaId.Split(":")[0]
    task = CreateObject("roSGNode", "TrailerTask")
    if meta <> invalid
        if Str_Of(meta.imdb) <> "" then imdb = meta.imdb
        task.localYt = meta.trailerLocal
        task.ytIds = meta.trailerYt
        task.urls = meta.trailerUrls
    end if
    if imdb = "" and meta = invalid then return
    task.imdb = imdb
    task.kind = Str_Of(item.itemType)
    task.tag = item.metaId
    task.observeField("result", "onCardTrailer")
    task.control = "RUN"
    m.cardTask = task
end sub

sub onCardTrailer(event as object)
    m.lastAct = "onCardTrailer"
    task = event.getRoSGNode()
    if m.cardTask = invalid or not task.isSameNode(m.cardTask) then return
    m.cardTask = invalid
    r = task.result
    if r = invalid or Str_Of(r.url) = "" or m.cardItem = invalid then return
    if m.cardItem.metaId <> task.tag then return
    if m.trailerToHero
        if m.busy or m.area <> "page" or overlayOpen() then return
        m.heroTrailerOn = true
        m.hero.muted = m.ui.expandMuted
        full = {}
        full.Append(r)
        full.full = true
        m.hero.trailer = full
        return
    end if
    if m.expanded = invalid or not m.expanded.open then return
    m.expanded.muted = m.ui.expandMuted
    m.expanded.trailer = r
end sub

function Kb_Text(dlg as object) as string
    text = ""
    if dlg.hasField("text") then text = Str_Of(dlg.text)
    kb = invalid
    if dlg.hasField("keyboard") then kb = dlg.keyboard
    if text = "" and kb <> invalid
        if kb.hasField("text") then text = Str_Of(kb.text)
        if text = "" and kb.hasField("textEditBox") and kb.textEditBox <> invalid then text = Str_Of(kb.textEditBox.text)
    end if
    return text.Trim()
end function

sub Logo_Start(item as object)
    if m.logoTask <> invalid then m.logoTask.unobserveField("logo")
    m.logoTask = CreateObject("roSGNode", "LogoTask")
    m.logoTask.kind = item.itemType
    m.logoTask.metaId = item.metaId
    m.logoTask.observeField("logo", "onLogoFound")
    m.logoTask.control = "RUN"
end sub

sub onLogoFound(event as object)
    m.lastAct = "onLogoFound"
    task = event.getRoSGNode()
    id = task.metaId
    logo = task.logo
    if m.logoCache = invalid then m.logoCache = {}
    budget = m.budget
    if type(budget) <> "roAssociativeArray" then budget = DP_Budget(m.perfProfile)
    maxLogos = ToInt(budget.logoCache, 300)
    if maxLogos < 20 then maxLogos = 20
    if m.logoCache.Count() > maxLogos then m.logoCache = {}
    m.logoCache[id] = logo
    item = m.heroItem
    if item = invalid or item.metaId <> id or m.metaCache[id] <> invalid then return
    d = heroData(item, invalid)
    if logo <> "" then d.logo = logo
    m.hero.data = d
end sub

sub Update_Start()
    store = not CreateObject("roAppInfo").IsDev()
    if store
        cur = CreateObject("roAppInfo").GetVersion()
        prev = Str_Of(St_Get("lastVersion", ""))
        St_Set("lastVersion", cur)
        if prev = "" or prev = cur then return
    end if
    m.updateTask = CreateObject("roSGNode", "UpdateTask")
    m.updateTask.store = store
    m.updateTask.lang = Str_Of(m.global.uiLang)
    m.updateTask.seen = Str_Of(St_Get("updateSeen", ""))
    m.updateTask.observeField("result", "onUpdateResult")
    m.updateTask.control = "RUN"
end sub

sub onUpdateResult()
    m.lastAct = "onUpdateResult"
    r = m.updateTask.result
    m.updateTask = invalid
    if type(r) <> "roAssociativeArray" or Str_Of(r.version) = "" then return
    m.updateInfo = r
    m.updateTimer = CreateObject("roSGNode", "Timer")
    m.updateTimer.duration = 2
    m.updateTimer.repeat = true
    m.updateTimer.observeField("fire", "onUpdateTimer")
    m.updateTimer.control = "start"
    onUpdateTimer()
end sub

sub onUpdateTimer()
    m.lastAct = "onUpdateTimer"
    if m.updateInfo = invalid then return
    if m.updatePrompt <> invalid and m.updatePrompt.visible then return
    if overlayOpen() or m.top.dialog <> invalid or m.page <> "home" then return
    m.updateTimer.control = "stop"
    Update_Ensure()
    if m.updatePrompt = invalid then return
    m.updatePrompt.info = m.updateInfo
    m.updatePrompt.visible = true
    m.updatePrompt.setFocus(true)
end sub

sub onUpdateEvent()
    m.lastAct = "onUpdateEvent"
    if m.updateInfo <> invalid then St_Set("updateSeen", Str_Of(m.updateInfo.tag))
    m.updateInfo = invalid
    if m.updatePrompt <> invalid then m.updatePrompt.visible = false
    Update_Unload()
    focusCurrent()
end sub

sub onHeroImmersive()
    m.lastAct = "onHeroImmersive"
    if not m.hero.immersive
        Rows_Restore()
        return
    end if
    if Bool_Of(m.immersiveOn, false) then return
    if m.page <> "home" or m.area <> "page" or overlayOpen() or m.busy or not m.homeRows.isInFocusChain()
        Hero_EndImmersive()
        return
    end if
    m.immersiveOn = true
    Gif_Hide()
    m.expandTimer.control = "stop"
    m.homeRows.opacity = 0
    if m.expanded <> invalid then m.expanded.opacity = 0
    m.nav.opacity = 0
    m.top.setFocus(true)
end sub

sub Hero_EndImmersive()
    m.heroTrailerOn = false
    m.hero.trailer = {}
    Rows_Restore()
end sub

sub Rows_Restore()
    was = Bool_Of(m.immersiveOn, false)
    m.immersiveOn = false
    m.homeRows.opacity = 1
    if m.expanded <> invalid then m.expanded.opacity = 1
    m.nav.opacity = 1
    if was and (m.top.hasFocus() or m.hero.hasFocus()) then focusCurrent()
end sub

sub Progress_Soon()
    integ = St_Integrations()
    if integ.nuvioAccess = "" and Track_CwSource(integ) = "" and Track_LibSource(integ) = "" then return
    m.progressSoon.control = "stop"
    m.progressSoon.control = "start"
end sub

sub onProgressTimer()
    m.lastAct = "onProgressTimer"
    if m.progressTask <> invalid then return
    if m.accountTask <> invalid or m.pushTask <> invalid or Player_IsOpen() or m.busy
        m.progressSoon.control = "stop"
        m.progressSoon.control = "start"
        return
    end if
    integ = St_Integrations()
    if integ.nuvioAccess = "" and Track_CwSource(integ) = "" and Track_LibSource(integ) = "" then return
    m.progressTask = CreateObject("roSGNode", "AccountTask")
    m.progressTask.mode = "nuvioProgress"
    m.progressTask.observeField("result", "onProgressRefreshed")
    m.progressTask.control = "RUN"
end sub

sub onProgressRefreshed(event as object)
    m.lastAct = "onProgressRefreshed"
    task = event.getRoSGNode()
    if m.progressTask = invalid or not task.isSameNode(m.progressTask) then return
    m.progressTask = invalid
    r = task.result
    if type(r) = "roAssociativeArray" then St_ApplyFileIndex(r.files)
    if r = invalid or not Bool_Of(r.ok, false)
        m.progressFails = ToInt(m.progressFails, 0) + 1
        if m.progressFails <= 3
            m.progressSoon.control = "stop"
            m.progressSoon.control = "start"
        end if
        return
    end if
    m.progressFails = 0
    m.watchedCache = invalid
    refreshContinueRow()
    m.cwHad = false
    root = m.homeRows.content
    if root <> invalid
        for i = 0 to root.getChildCount() - 1
            if Cw_IsRow(root.getChild(i)) then m.cwHad = true
        end for
    end if
    if m.page = "library" then buildLibrary()
end sub

sub Ambient_Poke()
    m.lastAct = "Ambient_Poke"
    if m.ambientClock <> invalid then m.ambientClock.Mark()
end sub

function Ambient_Allowed() as boolean
    if not Bool_Of(St_Pref("ambientOn"), false) then return false
    if not Bool_Of(m.homeLoaded, false) or m.busy or Bool_Of(m.immersiveOn, false) then return false
    if m.top.dialog <> invalid or overlayOpen() then return false
    pages = { home: true, library: true, folder: true, search: true, discover: true }
    return pages.DoesExist(Str_Of(m.page))
end function

sub onAmbientTimer()
    m.lastAct = "onAmbientTimer"
    if m.ambient <> invalid and m.ambient.active then return
    if not Ambient_Allowed()
        Ambient_Poke()
        return
    end if
    minutes = ToInt(St_Pref("ambientMinutes"), 5)
    if minutes < 1 then minutes = 1
    if m.ambientClock.TotalSeconds() < minutes * 60 then return
    slides = Ambient_Slides()
    if slides.Count() = 0
        Ambient_Poke()
        return
    end if
    hideExpanded()
    if Bool_Of(m.heroTrailerOn, false)
        m.heroTrailerOn = false
        m.hero.trailer = {}
    end if
    Gif_Hide()
    Ambient_Ensure()
    if m.ambient = invalid then return
    m.ambient.slides = slides
    m.ambient.active = true
end sub

sub Ambient_Close()
    m.lastAct = "Ambient_Close"
    if m.ambient = invalid or not m.ambient.active then return
    m.ambient.active = false
    Ambient_Poke()
    focusCurrent()
end sub

function Ambient_Slides() as object
    root = m.homeRows.content
    groups = []
    order = []
    if root <> invalid
        for i = 0 to root.getChildCount() - 1
            row = root.getChild(i)
            if not Cw_IsRow(row)
                key = Home_RowKey(row)
                cut = Instr(1, key, "#")
                if cut > 0 then key = Left(key, cut - 1)
                index = -1
                for j = 0 to order.Count() - 1
                    if order[j] = key then index = j
                end for
                if index < 0 and order.Count() < 3
                    order.Push(key)
                    groups.Push([])
                    index = order.Count() - 1
                end if
                if index >= 0
                    for k = 0 to row.getChildCount() - 1
                        item = row.getChild(k)
                        if groups[index].Count() < 10 and item.itemType <> "folder" and item.itemType <> "seeall" then groups[index].Push(item)
                    end for
                end if
            end if
        end for
    end if
    picked = []
    seen = {}
    for n = 0 to 9
        for each g in groups
            if n < g.Count() and picked.Count() < 30
                item = g[n]
                id = Str_Of(item.metaId)
                if id = "" or not seen.DoesExist(id)
                    seen[id] = true
                    slide = Ambient_Slide(item)
                    if slide <> invalid then picked.Push(slide)
                end if
            end if
        end for
    end for
    for i = picked.Count() - 1 to 1 step -1
        j = Rnd(i + 1) - 1
        tmp = picked[i]
        picked[i] = picked[j]
        picked[j] = tmp
    end for
    return picked
end function

function Ambient_Slide(item as object) as dynamic
    meta = invalid
    if m.metaCache <> invalid then meta = m.metaCache[Str_Of(item.metaId)]
    background = Str_Of(item.background)
    if background = "" and meta <> invalid then background = Str_Of(meta.background)
    if background = "" and Left(Str_Of(item.metaId), 2) = "tt" then background = Img_Background(item.metaId)
    if background = "" then return invalid
    logo = Str_Of(item.logo)
    if meta <> invalid and Str_Of(meta.logo) <> "" then logo = meta.logo
    if logo = "" and Left(Str_Of(item.metaId), 2) = "tt" then logo = Img_Logo(item.metaId)
    if m.logoCache <> invalid and Str_Of(m.logoCache[item.metaId]) <> "" then logo = m.logoCache[item.metaId]
    genres = []
    if meta <> invalid and type(meta.genres) = "roArray"
        for each g in meta.genres
            if IsStr(g) and genres.Count() < 3 then genres.Push(g)
        end for
    end if
    return { background: Img_Sized(Str_Of(background), DP_ImageSize("background", m.perfProfile)), logo: Img_Sized(Str_Of(logo), DP_ImageSize("logo", m.perfProfile)), title: Str_Of(item.title), genres: genres.Join("  •  ") }
end function

function Gif_Bind() as boolean
    if m.gifArt <> invalid and m.gifLayer <> invalid then return true
    if not Bool_Of(m.gifsEnabled, false) then return false
    if m.gifHost = invalid then m.gifHost = m.top.findNode("gifHost")
    if m.gifHost = invalid then return false
    layer = CreateObject("roSGNode", "Group")
    if layer = invalid then return false
    layer.id = "gifLayer"
    layer.visible = false
    art = CreateObject("roSGNode", "Group")
    art.id = "gifArt"
    layer.appendChild(art)
    caps = CreateObject("roSGNode", "Group")
    caps.id = "gifCaps"
    layer.appendChild(caps)
    ring = CreateObject("roSGNode", "Poster")
    ring.id = "gifRing"
    ring.uri = "pkg:/images/iring.9.png"
    layer.appendChild(ring)
    m.gifHost.appendChild(layer)
    m.gifArt = art
    m.gifLayer = layer
    m.gifCaps = caps
    m.gifRing = ring
    return true
end function

sub onGifCard()
    m.lastAct = "onGifCard"
    if not Bool_Of(m.gifsEnabled, false) then return
    if not Gif_Bind() then return
    Gif_Hide()
    if m.gifArt = invalid or not m.global.hasField("gifCard") then return
    if m.global.gifCard = invalid or m.global.gifUrl = "" then return
    if m.gifTimer = invalid then return
    m.gifTimer.control = "stop"
    m.gifTimer.control = "start"
end sub

sub Gif_Hide()
    if m.gifTimer <> invalid then m.gifTimer.control = "stop"
    if m.gifWait <> invalid then m.gifWait.control = "stop"
    if m.gifTick <> invalid then m.gifTick.control = "stop"
    if m.gifLayer <> invalid then m.gifLayer.visible = false
    Gif_CardArt(true)
    for each p in m.gifPosters
        p.unobserveField("loadStatus")
        p.uri = ""
        p.visible = false
    end for
    if m.gifArt <> invalid and m.gifArt.getChildCount() > 0 then m.gifArt.removeChildrenIndex(m.gifArt.getChildCount(), 0)
    m.gifPosters = []
    m.gifState = {}
    m.gifUrl = ""
    m.gifLoading = 0
    m.gifLoadNext = 0
    m.gifPlayed = false
    m.gifShown = -1
    m.gifEnd = 0
end sub

sub Gif_Show()
    m.lastAct = "Gif_Show"
    if not Bool_Of(m.gifsEnabled, false) then return
    if not Gif_Bind() then return
    if not m.global.hasField("gifCard") or not m.global.hasField("gifUrl") then return
    card = m.global.gifCard
    url = m.global.gifUrl
    if m.gifArt = invalid or m.gifLayer = invalid or card = invalid or url = "" or overlayOpen() or m.top.dialog <> invalid then return
    w = Int(card.width)
    h = Int(card.height)
    if w <= 0 or h <= 0 then return
    spot = Gif_Spot(card)
    if spot = invalid then return
    m.gifLayer.translation = spot
    m.gifArt.translation = [6, 6]
    if m.gifRing <> invalid
        m.gifRing.width = w
        m.gifRing.height = h
        m.gifRing.blendColor = m.accent
    end if
    Gif_Caps(m.gifCaps, w, h, 22, "0x0C0C0FFF")
    low = LCase(url)
    if Instr(1, low, "giphy.com") > 0 and Instr(1, low, ".mp4") > 0 then url = url.Replace(".mp4", ".gif")
    if Instr(1, LCase(url), ".mp4") > 0 then return
    m.gifUrl = url
    m.gifSize = [w - 12, h - 12]
    m.gifStage = 0
    if Instr(1, LCase(url), "postimg.cc") > 0 then m.gifStage = 1
    Gif_Load()
end sub

sub Gif_Caps(parent as object, w as integer, h as integer, radius as integer, color as string)
    if parent = invalid then return
    caps = parent.findNode("maskCaps")
    if caps = invalid
        caps = parent.createChild("Group")
        caps.id = "maskCaps"
        for each name in ["tl", "tr", "bl", "br"]
            p = caps.createChild("Poster")
            p.id = "cap_" + name
            p.uri = "pkg:/images/cap_" + name + ".png"
        end for
    end if
    caps.visible = true
    spots = { tl: [0, 0], tr: [w - radius, 0], bl: [0, h - radius], br: [w - radius, h - radius] }
    for each name in spots
        p = caps.findNode("cap_" + name)
        p.width = radius
        p.height = radius
        p.translation = spots[name]
        p.blendColor = color
    end for
end sub

function Gif_FrameCount() as integer
    b = m.budget
    if type(b) = "roAssociativeArray" and ToInt(b.gifFrames, 0) > 0 then return ToInt(b.gifFrames, 12)
    if Perf_Light() then return 8
    return 12
end function

function Gif_Window() as integer
    b = m.budget
    if type(b) = "roAssociativeArray" and ToInt(b.gifWindow, 0) > 0 then return ToInt(b.gifWindow, 3)
    if Perf_Light() then return 2
    return 3
end function

function Gif_MinFrames() as integer
    b = m.budget
    if type(b) = "roAssociativeArray" and ToInt(b.gifMinFrames, 0) > 0 then return ToInt(b.gifMinFrames, 6)
    if Perf_Light() then return 4
    return 6
end function

function Gif_FrameUrl(index as integer) as string
    w = m.gifSize[0].ToStr()
    h = m.gifSize[1].ToStr()
    source = m.gifUrl
    if m.gifStage = 1 then source = "https://external-content.duckduckgo.com/iu/?u=" + m.gifUrl.EncodeUriComponent()
    return "https://wsrv.nl/?url=" + source.EncodeUriComponent() + "&w=" + w + "&h=" + h + "&fit=cover&output=jpg&q=82&n=1&page=" + index.ToStr()
end function

sub Gif_Load()
    if m.gifWait = invalid or m.gifTick = invalid then return
    m.gifWait.control = "stop"
    m.gifTick.control = "stop"
    m.gifPlayed = false
    count = Gif_FrameCount()
    m.gifEnd = count
    m.gifShown = -1
    m.gifState = {}
    m.gifLoading = 0
    m.gifLoadNext = 0
    if m.gifArt = invalid then return
    for each p in m.gifPosters
        p.unobserveField("loadStatus")
        p.uri = ""
        p.visible = false
    end for
    if m.gifArt.getChildCount() > 0 then m.gifArt.removeChildrenIndex(m.gifArt.getChildCount(), 0)
    m.gifPosters = []
    for i = 0 to count - 1
        p = m.gifArt.createChild("Poster")
        p.loadDisplayMode = "scaleToZoom"
        p.visible = false
        p.width = m.gifSize[0]
        p.height = m.gifSize[1]
        p.loadWidth = m.gifSize[0]
        p.loadHeight = m.gifSize[1]
        if not p.hasField("frame") then p.addField("frame", "integer", false)
        p.frame = i
        p.observeField("loadStatus", "onGifFrame")
        m.gifPosters.Push(p)
    end for
    m.gifLastState = "0/" + count.ToStr() + " (" + m.gifStage.ToStr() + ")"
    m.gifWait.control = "start"
    Gif_Pump()
end sub

sub Gif_Pump()
    if m.gifUrl = "" or m.gifArt = invalid then return
    limit = Gif_Window()
    while m.gifLoadNext < m.gifEnd and m.gifLoadNext < m.gifPosters.Count() and m.gifLoading < limit
        p = m.gifPosters[m.gifLoadNext]
        m.gifLoadNext = m.gifLoadNext + 1
        m.gifLoading = m.gifLoading + 1
        p.uri = Gif_FrameUrl(p.frame)
    end while
end sub

sub onGifFrame(event as object)
    m.lastAct = "onGifFrame"
    p = event.getRoSGNode()
    if m.gifUrl = "" or p = invalid then return
    i = p.frame
    if i < 0 or i >= m.gifPosters.Count() then return
    if not m.gifPosters[i].isSameNode(p) then return
    st = event.getData()
    if st = "loading" then return
    if m.gifLoading > 0 then m.gifLoading = m.gifLoading - 1
    if st = "ready"
        m.gifState[i.ToStr()] = true
    else if st = "failed"
        if i = 0
            Gif_Next()
            return
        end if
        if i < m.gifEnd then m.gifEnd = i
        if m.gifLoadNext > m.gifEnd then m.gifLoadNext = m.gifEnd
    else
        return
    end if
    Gif_Pump()
    ready = Gif_Ready()
    m.gifLastState = ready.ToStr() + "/" + m.gifEnd.ToStr() + " (" + m.gifStage.ToStr() + ")"
    if m.gifPlayed then return
    need = Gif_MinFrames()
    if m.gifEnd < need then need = m.gifEnd
    if need > 0 and ready >= need then Gif_Start()
end sub

sub Gif_Start()
    if m.gifLayer = invalid or m.gifWait = invalid or m.gifTick = invalid then return
    if not m.global.hasField("gifCard") then return
    m.gifPlayed = true
    m.gifWait.control = "stop"
    m.gifLayer.visible = m.global.gifCard <> invalid and not overlayOpen()
    if not m.gifLayer.visible then return
    Gif_CardArt(false)
    onGifTick()
    if Gif_Ready() > 1 then m.gifTick.control = "start"
end sub

function Gif_Ready() as integer
    n = 0
    while n < m.gifEnd and m.gifState.DoesExist(n.ToStr())
        n = n + 1
    end while
    return n
end function

sub onGifTick()
    m.lastAct = "onGifTick"
    if m.gifUrl = "" then return
    count = Gif_Ready()
    if count < 1 then return
    nextFrame = m.gifShown + 1
    if nextFrame >= count then nextFrame = 0
    if nextFrame = m.gifShown then return
    m.gifPosters[nextFrame].visible = true
    if m.gifShown >= 0 then m.gifPosters[m.gifShown].visible = false
    m.gifShown = nextFrame
end sub

sub onGifWait()
    m.lastAct = "onGifWait"
    if m.gifArt = invalid or m.gifUrl = "" then return
    if m.gifPlayed then return
    if Gif_Ready() > 0
        m.gifEnd = Gif_Ready()
        Gif_Start()
        return
    end if
    Gif_Next()
end sub

sub Gif_Next()
    if m.gifUrl = "" then return
    if m.gifStage >= 1
        m.gifLastState = "error (" + m.gifStage.ToStr() + ")"
        if m.gifWait <> invalid then m.gifWait.control = "stop"
        if m.gifLayer <> invalid then m.gifLayer.visible = false
        Gif_CardArt(true)
        return
    end if
    m.gifStage = m.gifStage + 1
    Gif_Load()
end sub

function Gif_Spot(card as object) as dynamic
    rows = activeRows()
    if rows = invalid or not rows.hasFocus()
        rows = card.getParent()
        while rows <> invalid and rows.subtype() <> "RowList"
            rows = rows.getParent()
        end while
    end if
    if rows = invalid then return invalid
    focus = rows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 2 then return invalid
    x = 0
    y = 0
    node = rows
    while node <> invalid
        t = node.translation
        if type(t) = "roArray" and t.Count() > 1
            x = x + t[0]
            y = y + t[1]
        end if
        node = node.getParent()
    end while
    shift = Arr_At(rows.focusXOffset, focus[0])
    if shift <> invalid then x = x + shift
    if rows.rowFocusAnimationStyle = "floatingFocus"
        gap = Arr_At(rows.rowItemSpacing, focus[0])
        space = 0
        if type(gap) = "roArray" and gap.Count() > 0 then space = gap[0]
        x = x + focus[1] * (card.width + space)
    end if
    label = Arr_At(rows.showRowLabel, focus[0])
    if label = invalid or label = true
        y = y + Rows_LabelHeight(rows)
        offset = Arr_At(rows.rowLabelOffset, focus[0])
        if type(offset) = "roArray" and offset.Count() > 1 then y = y + offset[1]
    end if
    return [x, y]
end function

sub Gif_CardArt(show as boolean)
    if show
        if m.gifHidden <> invalid then m.gifHidden.opacity = 1
        m.gifHidden = invalid
        return
    end if
    if not m.global.hasField("gifCard") then return
    card = m.global.gifCard
    if card = invalid then return
    art = card.findNode("art")
    if art = invalid then return
    if m.gifHidden <> invalid and not m.gifHidden.isSameNode(art) then m.gifHidden.opacity = 1
    art.opacity = 0
    m.gifHidden = art
end sub
