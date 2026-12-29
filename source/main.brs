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
    fields = { uiLang: lang, i18n: table }
    if lang <> "es" and table.Count() > 0
        manifest = {}
        try
            mf = ParseJson(ReadAsciiFile("pkg:/assets/i18n_partitions.json"))
            if type(mf) = "roAssociativeArray" then manifest = mf
        catch e
        end try
        for each ns in manifest
            keys = manifest[ns]
            if type(keys) = "roArray"
                part = {}
                for each key in keys
                    if key <> invalid and GetInterface(key, "ifString") <> invalid and table.DoesExist(key) then part[key] = table[key]
                end for
                fields["i18n_" + ns] = part
            end if
        end for
    end if
    screen.getGlobalNode().addFields(fields)
    Main_WriteBootIndex()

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

function Main_MirrorEligible(key as string) as boolean
    if key = "" or key = "nuvio_boot_idx" then return false
    if Left(key, 5) = "home_" or Left(key, 10) = "manifests_" or Left(key, 5) = "iptv_" then return false
    return true
end function

sub Main_WriteBootIndex()
    files = {}
    ok = false
    try
        fs = CreateObject("roFileSystem")
        if fs <> invalid
            if fs.Exists("tmp:/")
                for each item in fs.GetDirectoryListing("tmp:/")
                    if LCase(Right(item, 5)) = ".json"
                        key = Left(item, Len(item) - 5)
                        if key <> "nuvio_boot_idx" and not files.DoesExist(key) then files[key] = "tmp:/" + item
                    end if
                end for
            end if
            mirrored = 0
            if fs.Exists("cachefs:/")
                for each item in fs.GetDirectoryListing("cachefs:/")
                    if LCase(Right(item, 5)) = ".json"
                        key = Left(item, Len(item) - 5)
                        if key <> "nuvio_boot_idx" and not files.DoesExist(key)
                            src = "cachefs:/" + item
                            dst = "tmp:/" + item
                            chosen = src
                            if Main_MirrorEligible(key) and mirrored < 2097152
                                try
                                    st = fs.Stat(src)
                                    sz = 0
                                    if type(st) = "roAssociativeArray" and st.size <> invalid then sz = Int(st.size)
                                    if sz > 0 and sz <= 524288 and mirrored + sz <= 2097152
                                        if fs.CopyFile(src, dst) and fs.Exists(dst)
                                            chosen = dst
                                            mirrored = mirrored + sz
                                        end if
                                    end if
                                catch e
                                end try
                            end if
                            files[key] = chosen
                        end if
                    end if
                end for
            end if
            ok = true
        end if
    catch e
        print "[boot] index err: "; e.message
    end try
    if ok
        try
            WriteAsciiFile("tmp:/nuvio_boot_idx.json", FormatJson({ ok: true, files: files }))
        catch e
        end try
    end if
end sub
