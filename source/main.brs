sub Main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)

    lang = UiLanguage()
    table = {}
    if lang <> "es"
        parsed = ParseJson(ReadAsciiFile("pkg:/locale/" + lang + ".json"))
        if type(parsed) = "roAssociativeArray" then table = parsed
    end if
    bootIdx = Index_BootStoreFiles()
    screen.getGlobalNode().addFields({ uiLang: lang, i18n: table, storeIndexReady: bootIdx.ready, storeFiles: bootIdx.files })

    ' Shell unificada: MainScene resuelve perfiles low/mid/high en runtime (DeviceProfile).
    scene = screen.CreateScene("MainScene")
    if scene = invalid then scene = screen.CreateScene("MainScene")
    scene.observeField("exitApp", port)
    screen.Show()
    scene.screenReady = true

    if type(args) = "roAssociativeArray" and args.addon_url <> invalid
        scene.externalInput = args
    end if
    if type(args) = "roAssociativeArray" and args.contentId <> invalid
        scene.deepLink = { contentId: args.contentId, mediaType: args.mediaType }
    end if

    input = CreateObject("roInput")
    input.SetMessagePort(port)
    memMon = CreateObject("roAppMemoryMonitor")
    if memMon <> invalid
        memMon.SetMessagePort(port)
        memMon.EnableMemoryWarningEvent(true)
    end if
    devInfo = CreateObject("roDeviceInfo")
    devInfo.SetMessagePort(port)
    devInfo.EnableLowGeneralMemoryEvent(true)

    while true
        msg = wait(0, port)
        msgType = type(msg)
        if msgType = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        else if msgType = "roSGNodeEvent"
            if msg.getField() = "exitApp" and msg.getData() = true then return
        else if msgType = "roAppMemoryNotificationEvent"
            scene.memWarning = true
        else if msgType = "roDeviceInfoEvent"
            if Main_IsLowMemEvent(msg.GetInfo()) then scene.memWarning = true
        else if msgType = "roInputEvent"
            info = msg.GetInfo()
            if info <> invalid and info.contentId <> invalid
                scene.deepLink = { contentId: info.contentId, mediaType: info.mediaType }
            else if info <> invalid
                scene.externalInput = info
            end if
        end if
    end while
end sub

function UiLanguage() as string
    choice = "auto"
    section = CreateObject("roRegistrySection", "nuviotv")
    if section.Exists("settings")
        saved = ParseJson(section.Read("settings"))
        if type(saved) = "roAssociativeArray"
            value = saved["uiLang"]
            if value <> invalid and GetInterface(value, "ifString") <> invalid then choice = value
        end if
    end if
    codes = ["es", "en", "pt", "fr", "de", "it", "nl", "pl", "tr", "ro", "cs", "hu"]
    locale = LCase(Left(CreateObject("roDeviceInfo").GetCurrentLocale(), 2))
    found = "en"
    for each c in codes
        if c = locale then found = c
    end for
    for each c in codes
        if c = choice then found = c
    end for
    return found
end function

function Main_IsLowMemEvent(info as dynamic) as boolean
    if type(info) <> "roAssociativeArray" then return false
    if not info.DoesExist("generalMemoryLevel") then return false
    raw = info.generalMemoryLevel
    if raw = invalid or GetInterface(raw, "ifString") = invalid then return false
    lvl = LCase(raw.Trim())
    return lvl <> "" and lvl <> "normal"
end function

function Index_BootStoreFiles() as object
    files = {}
    ok = false
    try
        fs = CreateObject("roFileSystem")
        if fs <> invalid
            for each root in ["cachefs:/", "tmp:/"]
                if fs.Exists(root)
                    for each item in fs.GetDirectoryListing(root)
                        if LCase(Right(item, 5)) = ".json"
                            key = Left(item, Len(item) - 5)
                            if not files.DoesExist(key) then files[key] = root + item
                        end if
                    end for
                end if
            end for
            ok = true
        end if
    catch e
        print "[boot] store preindex err: "; e.message
    end try
    return { files: files, ready: ok }
end function
