' UtilPure.brs - nucleo puro de utilidades sin dependencias de I18n, Store, Http ni UI.
' Seguro de incluir en cualquier componente o Task; no llama a la funcion de traduccion L ni a UtilApp.
function IsStr(v as dynamic) as boolean
    if v = invalid then return false
    return GetInterface(v, "ifString") <> invalid
end function
function IsBool(v as dynamic) as boolean
    if v = invalid then return false
    return GetInterface(v, "ifBoolean") <> invalid
end function
function Re_Get(pattern as string, flags = "" as string) as object
    if m.reCache = invalid then m.reCache = {}
    key = flags + "|" + pattern
    hit = m.reCache[key]
    if hit <> invalid then return hit
    re = CreateObject("roRegex", pattern, flags)
    if re = invalid then return invalid
    if m.reCache.Count() < 64 then m.reCache[key] = re
    return re
end function
function ToInt(v as dynamic, fallback as integer) as integer
    if v = invalid then return fallback
    if GetInterface(v, "ifString") <> invalid then return v.ToInt()
    if GetInterface(v, "ifInt") <> invalid then return v
    if GetInterface(v, "ifLongInt") <> invalid then return v
    if GetInterface(v, "ifFloat") <> invalid then return Int(v)
    if GetInterface(v, "ifDouble") <> invalid then return Int(v)
    return fallback
end function
function Str_Of(v as dynamic) as string
    if IsStr(v) then return v
    return ""
end function
function Rating_Text(v as dynamic) as string
    s = Str_Any(v).Trim()
    if s = "" then return ""
    x = Val(s)
    if x <= 0 then return ""
    if x > 10 then x = x / 10
    r = Int(x * 10 + 0.5)
    return Int(r / 10).ToStr() + "." + (r Mod 10).ToStr()
end function
function Img_Sized(url as string, size as string) as string
    marker = "image.tmdb.org/t/p/"
    at = Instr(1, url, marker)
    if at = 0 then return url
    start = at + Len(marker)
    slash = Instr(start, url, "/")
    if slash = 0 then return url
    current = Mid(url, start, slash - start)
    if current <> "original" and Left(current, 1) <> "w" then return url
    if current <> "original" and Val(Mid(current, 2)) <= Val(Mid(size, 2)) then return url
    return Left(url, start - 1) + size + Mid(url, slash)
end function

' ---- Fase 7: limites de textura para Hero/backdrops y resolucion de fondos ----
' La UI de Roku en TV 720p es 1280x720: cargar arte mayor dispara sg.scene.bitmap.big
' y consume VRAM sin beneficio visible. Los topes se aplican con loadDisplayMode
' limitSize para que el bitmap decodificado no exceda el presupuesto por perfil/UI.
function Art_UiName() as string
    try
        r = CreateObject("roDeviceInfo").GetUIResolution()
        if type(r) = "roAssociativeArray" and r.name <> invalid
            n = Str_Of(r.name).Trim()
            if n <> "" then return n
        end if
    catch e
    end try
    return "hd"
end function

function Art_ProfileOf(g as dynamic) as string
    try
        if type(g) = "roAssociativeArray" then
            if g.DoesExist("perfProfile") then
                p = Perf_NormalizeProfile(Str_Of(g.perfProfile))
                if p <> "" then return p
            end if
        else if g <> invalid and g.hasField("perfProfile") then
            p = Perf_NormalizeProfile(Str_Of(g.perfProfile))
            if p <> "" then return p
        end if
    catch e
    end try
    return "low"
end function

function Art_HeroDims(profile as dynamic, ui as dynamic) as object
    p = Perf_NormalizeProfile(profile)
    if p = "" then p = "low"
    u = LCase(Str_Of(ui).Trim())
    maxW = 1280
    maxH = 720
    if u = "sd" then
        maxW = 854
        maxH = 480
    else if u = "hd" then
        maxW = 1280
        maxH = 720
    else if u = "fhd" or u = "4k" or u = "uhd" then
        maxW = 1920
        maxH = 1080
    end if
    if p = "low" then
        if maxW > 960 then maxW = 960
        if maxH > 540 then maxH = 540
    else if p = "mid" then
        if maxW > 1280 then maxW = 1280
        if maxH > 720 then maxH = 720
    end if
    return { w: maxW, h: maxH }
end function

function Art_ImageSize(kind as string, profile as dynamic) as string
    p = Perf_NormalizeProfile(profile)
    if p = "" then p = "low"
    k = LCase(Str_Of(kind).Trim())
    if k = "logo" then
        if p = "low" then return "w342"
        return "w500"
    end if
    if p = "low" then return "w780"
    return "w1280"
end function

function Art_IsLocal(url as string) as boolean
    low = LCase(Str_Of(url).Trim())
    if low = "" then return false
    return Left(low, 8) = "cachefs:" or Left(low, 5) = "tmp:/"
end function

' Si el item ya fue localizado a cachefs:/p/ para la tarjeta, el fondo del Hero
' debe usar la URL remota original (no el poster cacheado en resolucion nativa).
function Art_Uncache(url as string, remote as string) as string
    u = Str_Of(url).Trim()
    r = Str_Of(remote).Trim()
    if u = "" then return r
    if Art_IsLocal(u) and r <> "" then return r
    return u
end function

function Art_HeroBg(background as string, remote as string, poster as string, metaId as string) as string
    bg = Str_Of(background).Trim()
    if Art_IsLocal(bg) then bg = ""
    if bg <> "" then return bg
    mid = Str_Of(metaId).Trim()
    if Left(mid, 2) = "tt" then
        base = mid.Split(":")[0]
        b2 = Img_Background(base)
        if b2 <> "" then return b2
    end if
    r = Str_Of(remote).Trim()
    if r <> "" then return r
    return Str_Of(poster).Trim()
end function

sub Art_ClampNode(node as dynamic, w as integer, h as integer)
    if node = invalid then return
    if w <= 0 or h <= 0 then return
    try
        node.loadDisplayMode = "limitSize"
        node.loadWidth = w
        node.loadHeight = h
    catch e
    end try
end sub


function Str_Any(v as dynamic) as string
    if v = invalid then return ""
    if IsStr(v) then return v
    if GetInterface(v, "ifLongInt") <> invalid then return Num_Whole(v)
    if GetInterface(v, "ifInt") <> invalid then return Str(v).Trim()
    if GetInterface(v, "ifFloat") <> invalid or GetInterface(v, "ifDouble") <> invalid
        d# = v
        if d# = Fix(d#) then return Num_Whole(d#)
        return Str(v).Trim()
    end if
    return ""
end function
function Num_Whole(d as double) as string
    negative = d < 0
    if negative then d = -d
    digits = ""
    while d >= 1
        q# = Fix(d / 10)
        digit = Int(d - q# * 10 + 0.5)
        if digit > 9 then digit = 9
        digits = digit.ToStr() + digits
        d = q#
    end while
    if digits = "" then digits = "0"
    if negative then digits = "-" + digits
    return digits
end function
function Num_Exact(text as string) as string
    found = Re_Get("^\s*(-?)([0-9]*)(?:\.([0-9]*))?(?:[eE]([+-]?[0-9]+))?\s*$", "").Match(text)
    if found.Count() < 2 then return ""
    whole = found[2]
    frac = ""
    if found.Count() > 3 then frac = found[3]
    shift = 0
    if found.Count() > 4 and found[4] <> "" then shift = found[4].ToInt()
    digits = whole + frac
    point = Len(whole) + shift
    if point <= 0 then return "0"
    while Len(digits) < point
        digits = digits + "0"
    end while
    out = Left(digits, point)
    while Len(out) > 1 and Left(out, 1) = "0"
        out = Mid(out, 2)
    end while
    if out = "" then out = "0"
    if found[1] = "-" and out <> "0" then out = "-" + out
    return out
end function
function Json_Parse(text as string) as dynamic
    if Instr(1, text, "ListId") > 0 then text = Json_FixIds(text)
    return ParseJson(text)
end function
function Json_FixIds(text as string) as string
    re = Re_Get("(" + chr(34) + "[A-Za-z]*ListId" + chr(34) + "\s*:\s*)(-?[0-9][0-9.eE+-]*)", "")
    out = ""
    rest = text
    while true
        found = re.Match(rest)
        if found.Count() < 3 then exit while
        at = Instr(1, rest, found[0])
        out = out + Left(rest, at - 1) + found[1] + chr(34) + Num_Exact(found[2]) + chr(34)
        rest = Mid(rest, at + Len(found[0]))
    end while
    return out + rest
end function
function Str_OneLine(v as dynamic) as string
    text = Str_Of(v).Trim()
    if text = "" then return ""
    re = Re_Get("\s*[\r\n]+\s*", "")
    return re.ReplaceAll(text, "  ·  ")
end function
function Str_FirstLine(v as dynamic) as string
    text = Str_Of(v).Trim()
    re = Re_Get("[\r\n]+", "")
    parts = re.Split(text)
    if parts.Count() = 0 then return ""
    return parts[0].Trim()
end function
function Fmt_Time(seconds as integer) as string
    if seconds < 0 then seconds = 0
    h = Int(seconds / 3600)
    mins = Int((seconds mod 3600) / 60)
    s = seconds mod 60
    ss = s.ToStr()
    if s < 10 then ss = "0" + ss
    if h > 0
        mm = mins.ToStr()
        if mins < 10 then mm = "0" + mm
        return h.ToStr() + ":" + mm + ":" + ss
    end if
    return mins.ToStr() + ":" + ss
end function
function Stream_Format(url as string) as string
    u = LCase(url)
    q = Instr(1, u, "?")
    path = u
    if q > 0 then path = Left(u, q - 1)
    if Instr(1, path, ".m3u8") > 0 or Instr(1, u, "m3u8") > 0 then return "hls"
    if Instr(1, u, "hls=true") > 0 or Instr(1, u, "hls=1") > 0 or Instr(1, u, "format=hls") > 0 then return "hls"
    if Instr(1, path, ".mpd") > 0 then return "dash"
    if Instr(1, path, ".mkv") > 0 or Instr(1, u, ".mkv") > 0 then return "mkv"
    if Instr(1, path, ".mp4") > 0 or Instr(1, path, ".m4v") > 0 or Instr(1, path, ".mov") > 0 or Instr(1, u, ".mp4") > 0 then return "mp4"
    if Instr(1, path, ".mp3") > 0 then return "mp3"
    return ""
end function
function Stream_Attempts(url as string, hint = "" as string) as object
    fmt = Stream_Format(url)
    if fmt = "" then fmt = hint
    u = LCase(url)
    q = Instr(1, u, "?")
    path = u
    if q > 0 then path = Left(u, q - 1)
    list = []
    isTs = Right(path, 3) = ".ts"
    if fmt <> ""
        list.Push({ url: url, fmt: fmt })
        list.Push({ url: url, fmt: "" })
    else if isTs
        if Instr(1, path, "/live/") > 0
            cut = Len(path) - 3
            list.Push({ url: Left(url, cut) + ".m3u8" + Mid(url, Len(path) + 1), fmt: "hls" })
        end if
        list.Push({ url: url, fmt: "" })
        list.Push({ url: url, fmt: "ts" })
        list.Push({ url: url, fmt: "hls" })
    else
        list.Push({ url: url, fmt: "" })
        list.Push({ url: url, fmt: "hls" })
        list.Push({ url: url, fmt: "mkv" })
    end if
    return list
end function
function Img_Fix(url as string) as string
    u = url.Trim()
    if LCase(Left(u, 19)) <> "https://github.com/" then return u
    q = Instr(1, u, "?")
    path = u
    if q > 0 then path = Left(u, q - 1)
    parts = Mid(path, 20).Split("/")
    if parts.Count() < 5 then return u
    if parts[2] <> "blob" and parts[2] <> "raw" then return u
    rest = []
    for i = 3 to parts.Count() - 1
        rest.Push(parts[i])
    end for
    return "https://raw.githubusercontent.com/" + parts[0] + "/" + parts[1] + "/" + rest.Join("/")
end function
function App_Edition() as string
    info = CreateObject("roAppInfo")
    edition = LCase(Str_Of(info.GetValue("edition")).Trim())
    if edition = "" and Instr(1, UCase(Str_Of(info.GetTitle())), "IPTV") > 0 then edition = "iptv"
    return edition
end function
sub Task_Yield(i as integer, every as integer)
    if i > 0 and i mod every = 0 and App_Lite() then sleep(30)
end sub
function App_Lite() as boolean
    if m.appLite <> invalid then return m.appLite
    m.appLite = Str_Of(CreateObject("roAppInfo").GetValue("lite")).Trim() = "1"
    return m.appLite
end function
function Mem_FreeMb() as integer
    try
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            avail = mon.GetChannelAvailableMemory()
            if avail <> invalid and avail > 0 then return Int(avail / 1024)
        end if
    catch e
        return 300
    end try
    return 300
end function
function App_Version() as string
    return CreateObject("roAppInfo").GetVersion() + " beta"
end function
' Fail-closed: solo un AA con result booleano true confirma soporte.
' Cualquier API ausente, invalid, excepcion o result no-booleano => false.
function Device_CanResult(r as dynamic) as boolean
    if type(r) <> "roAssociativeArray" then return false
    if not r.DoesExist("result") then return false
    if not IsBool(r.result) then return false
    return r.result
end function
' CanDecodeVideo usa claves en minusculas (compatibles con Roku OS < 14.1)
' y devuelve AA { result: Boolean, ... }. Cualquier fallo => false.
function Device_CanVideo(codec as string) as boolean
    c = LCase(Str_Of(codec).Trim())
    if c = "" then return false
    try
        info = CreateObject("roDeviceInfo")
        if info = invalid then return false
        r = info.CanDecodeVideo({ "codec": c })
        return Device_CanResult(r)
    catch e
        return false
    end try
end function
function Device_CanH264() as boolean
    if Device_CanVideo("mpeg4 avc") then return true
    return Device_CanVideo("h264")
end function
function Device_CanAV1() as boolean
    return Device_CanVideo("av1")
end function
function Device_CanVP9() as boolean
    return Device_CanVideo("vp9")
end function
' Guarda conservadora para HEVC: ademas del resultado crudo de la API,
' exige gfx/ui validos (fail-closed) y descarta 720p/SD/directfb.
function Device_HevcAllowed(raw as boolean, gfx as string, ui as string) as boolean
    if not raw then return false
    g = LCase(Str_Of(gfx).Trim())
    u = LCase(Str_Of(ui).Trim())
    if g = "" or g = "directfb" then return false
    if u = "" or u = "sd" or u = "hd" then return false
    return true
end function
function Device_CanHevc() as boolean
    raw = Device_CanVideo("hevc")
    if not raw then return false
    gfx = ""
    ui = ""
    try
        info = CreateObject("roDeviceInfo")
        if info <> invalid
            gfx = Str_Of(info.GetGraphicsPlatform())
            res = info.GetUIResolution()
            if type(res) = "roAssociativeArray" and res.name <> invalid then ui = Str_Of(res.name)
        end if
    catch e
        return false
    end try
    return Device_HevcAllowed(raw, gfx, ui)
end function
function Device_Can4K() as boolean
    try
        info = CreateObject("roDeviceInfo")
        if info = invalid then return false
        mode = LCase(Str_Of(info.GetVideoMode()))
        if Left(mode, 4) <> "2160" then return false
        return Device_CanHevc()
    catch e
        return false
    end try
end function
function Device_DisplayProps() as object
    try
        props = CreateObject("roDeviceInfo").GetDisplayProperties()
        if type(props) = "roAssociativeArray" then return props
    catch e
    end try
    return {}
end function
function Device_CanDV() as boolean
    props = Device_DisplayProps()
    if type(props) <> "roAssociativeArray" then return false
    return Bool_Of(props.DolbyVision, false)
end function
function Device_CanHDR10() as boolean
    props = Device_DisplayProps()
    if type(props) <> "roAssociativeArray" then return false
    return Bool_Of(props.Hdr10, false) or Bool_Of(props.Hdr10Plus, false)
end function
function Device_Audio() as object
    if m.audioCaps <> invalid and type(m.audioCaps) = "roAssociativeArray" then return m.audioCaps
    caps = { ac3: false, eac3: false, dts: false, truehd: false, multi: false }
    checks = {
        ac3: { "codec": "ac3" }
        eac3: { "codec": "eac3" }
        dts: { "codec": "dts" }
        truehd: { "codec": "truehd" }
        multi: { "codec": "aac", "chcnt": 6 }
    }
    try
        info = CreateObject("roDeviceInfo")
        if info <> invalid
            for each key in checks
                try
                    caps[key] = Device_CanResult(info.CanDecodeAudio(checks[key]))
                catch e
                    caps[key] = false
                end try
            end for
        end if
    catch e
    end try
    m.audioCaps = caps
    return caps
end function
function Net_Ip() as string
    info = CreateObject("roDeviceInfo")
    ips = info.GetIPAddrs()
    if ips <> invalid
        for each name in ips
            if IsStr(ips[name]) and ips[name] <> "" then return ips[name]
        end for
    end if
    return ""
end function
function Net_ServerUrl() as string
    ip = Net_Ip()
    if ip = "" then return ""
    return "http://" + ip + ":8888"
end function
function Net_QrUri(text as string) as string
    return "https://api.qrserver.com/v1/create-qr-code/?size=420x420&margin=14&data=" + text.EncodeUriComponent()
end function
function Bool_Of(v as dynamic, fallback as boolean) as boolean
    if IsBool(v) then return v
    return fallback
end function
function Addon_ImdbId(meta as dynamic) as string
    if type(meta) <> "roAssociativeArray" then return ""
    candidates = [meta.imdb_id, meta.imdbId, meta.imdb, meta.id]
    hints = meta.behaviorHints
    if type(hints) = "roAssociativeArray" then candidates.Push(hints.defaultVideoId)
    re = Re_Get("^tt\d+$", "")
    for each c in candidates
        if IsStr(c)
            if re.IsMatch(c) then return c
        end if
    end for
    return ""
end function
function Addon_UniqueIds(ids as object) as object
    out = []
    seen = {}
    for each id in ids
        if IsStr(id)
            if id <> "" and not seen.DoesExist(id)
                seen[id] = true
                out.Push(id)
            end if
        end if
    end for
    return out
end function
function Img_Logo(imdb as string) as string
    if imdb = "" then return ""
    return "https://images.metahub.space/logo/medium/" + imdb + "/img"
end function
function Img_Background(imdb as string) as string
    if imdb = "" then return ""
    return "https://images.metahub.space/background/medium/" + imdb + "/img"
end function
function Lang_Catalog() as object
    return [
        { code: "af", name: "Afrikaans" }
        { code: "sq", name: "Albanian" }
        { code: "am", name: "Amharic" }
        { code: "ar", name: "Arabic" }
        { code: "hy", name: "Armenian" }
        { code: "az", name: "Azerbaijani" }
        { code: "eu", name: "Basque" }
        { code: "be", name: "Belarusian" }
        { code: "bn", name: "Bengali" }
        { code: "bs", name: "Bosnian" }
        { code: "bg", name: "Bulgarian" }
        { code: "my", name: "Burmese" }
        { code: "ca", name: "Catalan" }
        { code: "zh", name: "Chinese" }
        { code: "zh-CN", name: "Chinese (Simplified)" }
        { code: "zh-TW", name: "Chinese (Traditional)" }
        { code: "hr", name: "Croatian" }
        { code: "cs", name: "Czech" }
        { code: "da", name: "Danish" }
        { code: "nl", name: "Dutch" }
        { code: "en", name: "English" }
        { code: "en-AU", name: "English (Australia)" }
        { code: "en-CA", name: "English (Canada)" }
        { code: "en-GB", name: "English (United Kingdom)" }
        { code: "et", name: "Estonian" }
        { code: "tl", name: "Filipino" }
        { code: "fi", name: "Finnish" }
        { code: "fr", name: "French" }
        { code: "gl", name: "Galician" }
        { code: "ka", name: "Georgian" }
        { code: "de", name: "German" }
        { code: "el", name: "Greek" }
        { code: "gu", name: "Gujarati" }
        { code: "he", name: "Hebrew" }
        { code: "hi", name: "Hindi" }
        { code: "hu", name: "Hungarian" }
        { code: "is", name: "Icelandic" }
        { code: "id", name: "Indonesian" }
        { code: "ga", name: "Irish" }
        { code: "it", name: "Italian" }
        { code: "ja", name: "Japanese" }
        { code: "kn", name: "Kannada" }
        { code: "kk", name: "Kazakh" }
        { code: "km", name: "Khmer" }
        { code: "ko", name: "Korean" }
        { code: "lo", name: "Lao" }
        { code: "lv", name: "Latvian" }
        { code: "lt", name: "Lithuanian" }
        { code: "mk", name: "Macedonian" }
        { code: "ms", name: "Malay" }
        { code: "ml", name: "Malayalam" }
        { code: "mt", name: "Maltese" }
        { code: "mr", name: "Marathi" }
        { code: "mn", name: "Mongolian" }
        { code: "ne", name: "Nepali" }
        { code: "no", name: "Norwegian" }
        { code: "fa", name: "Persian" }
        { code: "pl", name: "Polish" }
        { code: "pt-br", name: "Portuguese (Brazil)" }
        { code: "pt", name: "Portuguese (Portugal)" }
        { code: "pa", name: "Punjabi" }
        { code: "ro", name: "Romanian" }
        { code: "ru", name: "Russian" }
        { code: "sr", name: "Serbian" }
        { code: "si", name: "Sinhala" }
        { code: "sk", name: "Slovak" }
        { code: "sl", name: "Slovenian" }
        { code: "es", name: "Spanish" }
        { code: "es-419", name: "Spanish (Latin America)" }
        { code: "es-MX", name: "Spanish (Mexico)" }
        { code: "sw", name: "Swahili" }
        { code: "sv", name: "Swedish" }
        { code: "ta", name: "Tamil" }
        { code: "te", name: "Telugu" }
        { code: "th", name: "Thai" }
        { code: "tr", name: "Turkish" }
        { code: "uk", name: "Ukrainian" }
        { code: "ur", name: "Urdu" }
        { code: "uz", name: "Uzbek" }
        { code: "vi", name: "Vietnamese" }
        { code: "cy", name: "Welsh" }
        { code: "zu", name: "Zulu" }
    ]
end function
function Lang_CatalogName(code as string) as string
    c = LCase(code)
    for each e in Lang_Catalog()
        if LCase(e.code) = c then return e.name
    end for
    return ""
end function
function Lang_AliasMap() as object
    if m.langAliasMap <> invalid then return m.langAliasMap
    m.langAliasMap = {
        pob: "pt-br", pb: "pt-br", ptbr: "pt-br", "pt-br": "pt-br", "por-br": "pt-br", brazilian: "pt-br", "portuguese (brazil)": "pt-br", "portugues (brasil)": "pt-br", "português (brasil)": "pt-br", portuguesebrazil: "pt-br"
        "pt-pt": "pt-pt", ptpt: "pt-pt", "por-pt": "pt-pt", "portuguese (portugal)": "pt-pt", "português (portugal)": "pt-pt"
        por: "pt", pt: "pt", portuguese: "pt", portugues: "pt", "português": "pt"
        "es-419": "es-419", "es-la": "es-419", "es-mx": "es-419", "es-ar": "es-419", "es-cl": "es-419", "es-co": "es-419", "es-pe": "es-419", "es-ve": "es-419"
        lat: "es-419", esl: "es-419", spl: "es-419", latam: "es-419", latino: "es-419", "latin spanish": "es-419", "latin american spanish": "es-419", "español latino": "es-419", "spanish (latin america)": "es-419", "spanish (mexico)": "es-419"
        "es-es": "es-es", castellano: "es-es", "español (españa)": "es-es", "castilian": "es-es"
        spa: "es", esp: "es", es: "es", spanish: "es", espanol: "es", "español": "es"
        eng: "en", en: "en", english: "en", ingles: "en", "inglés": "en", "en-us": "en", "en-gb": "en", "en-au": "en", "en-ca": "en"
        "zh-cn": "zh-cn", "zh-hans": "zh-cn", "zho-hans": "zh-cn", chs: "zh-cn", "chinese (simplified)": "zh-cn"
        "zh-tw": "zh-tw", "zh-hk": "zh-tw", "zh-hant": "zh-tw", cht: "zh-tw", zht: "zh-tw", "chinese (traditional)": "zh-tw"
        yue: "zh-ca", "zh-ca": "zh-ca", cantonese: "zh-ca"
        chi: "zh", zho: "zh", zh: "zh", chinese: "zh", chino: "zh"
        fre: "fr", fra: "fr", fr: "fr", "fr-fr": "fr", "fr-ca": "fr", french: "fr", frances: "fr", "francés": "fr", "français": "fr"
        ger: "de", deu: "de", de: "de", "de-de": "de", german: "de", deutsch: "de", aleman: "de", "alemán": "de"
        ita: "it", it: "it", "it-it": "it", italian: "it", italiano: "it"
        jpn: "ja", ja: "ja", jap: "ja", japanese: "ja", japones: "ja", "japonés": "ja"
        kor: "ko", ko: "ko", korean: "ko", coreano: "ko"
        rus: "ru", ru: "ru", russian: "ru", ruso: "ru"
        ara: "ar", ar: "ar", arabic: "ar", arabe: "ar", "árabe": "ar"
        tur: "tr", tr: "tr", turkish: "tr", turco: "tr", "türkçe": "tr"
        pol: "pl", pl: "pl", polish: "pl", polaco: "pl", polski: "pl"
        dut: "nl", nld: "nl", nl: "nl", dutch: "nl", nederlands: "nl", holandes: "nl", "holandés": "nl"
        swe: "sv", sv: "sv", swedish: "sv", sueco: "sv"
        nor: "no", nob: "no", nno: "no", no: "no", norwegian: "no", noruego: "no"
        dan: "da", da: "da", danish: "da", danes: "da", "danés": "da"
        fin: "fi", fi: "fi", finnish: "fi", finlandes: "fi", "finlandés": "fi"
        gre: "el", ell: "el", el: "el", greek: "el", griego: "el"
        cze: "cs", ces: "cs", cs: "cs", czech: "cs", checo: "cs"
        hun: "hu", hu: "hu", hungarian: "hu", hungaro: "hu", "húngaro": "hu"
        rum: "ro", ron: "ro", ro: "ro", romanian: "ro", rumano: "ro"
        tha: "th", th: "th", thai: "th", tailandes: "th", "tailandés": "th"
        vie: "vi", vi: "vi", vietnamese: "vi", vietnamita: "vi"
        ind: "id", id: "id", "in": "id", indonesian: "id", indonesio: "id"
        may: "ms", msa: "ms", ms: "ms", malay: "ms", malayo: "ms"
        hin: "hi", hi: "hi", hindi: "hi"
        ukr: "uk", uk: "uk", ukrainian: "uk", ucraniano: "uk"
        bul: "bg", bg: "bg", bulgarian: "bg", bulgaro: "bg", "búlgaro": "bg"
        hrv: "hr", hr: "hr", hbs: "hr", croatian: "hr", croata: "hr"
        srp: "sr", sr: "sr", serbian: "sr", serbio: "sr"
        "sr-me": "sr-me", cnr: "sr-me", montenegrin: "sr-me"
        slo: "sk", slk: "sk", sk: "sk", slovak: "sk", eslovaco: "sk"
        slv: "sl", sl: "sl", slovenian: "sl", esloveno: "sl"
        heb: "he", he: "he", iw: "he", hebrew: "he", hebreo: "he"
        per: "fa", fas: "fa", fa: "fa", persian: "fa", persa: "fa"
        cat: "ca", ca: "ca", catalan: "ca", "catalán": "ca"
        baq: "eu", eus: "eu", eu: "eu", basque: "eu", euskera: "eu"
        glg: "gl", gl: "gl", galician: "gl", gallego: "gl"
        tam: "ta", ta: "ta", tamil: "ta"
        tel: "te", te: "te", telugu: "te"
        ben: "bn", bn: "bn", bengali: "bn"
        mar: "mr", mr: "mr", marathi: "mr"
        urd: "ur", ur: "ur", urdu: "ur"
        und: "und", unknown: "und", desconocida: "und", desconocido: "und"
    }
    return m.langAliasMap
end function
function Lang_Norm(raw as string) as string
    s = LCase(raw.Trim())
    if s = "" then return "und"
    if m.langNormCache = invalid then m.langNormCache = {}
    if m.langNormCache.DoesExist(s) then return m.langNormCache[s]
    c = s.Replace("_", "-")
    if c = "system" or c = "device" or c = "none" or c = "off" or c = "original" or c = "forced" or c = "default"
        return c
    end if
    aliases = Lang_AliasMap()
    res = ""
    if aliases.DoesExist(c)
        res = aliases[c]
    else if Instr(1, c, "-") > 0
        parts = c.Split("-")
        primary = parts[0].Trim()
        base = primary
        if aliases.DoesExist(primary) then base = Lang_Base(aliases[primary])
        if parts.Count() > 1
            reg = parts[1].Trim()
            cand = base + "-" + reg
            if aliases.DoesExist(cand)
                res = aliases[cand]
            else if base = "es" and (reg = "419" or reg = "la" or reg = "mx" or reg = "ar" or reg = "cl" or reg = "co" or reg = "pe")
                res = "es-419"
            else if base = "zh" and (reg = "cn" or reg = "hans")
                res = "zh-cn"
            else if base = "zh" and (reg = "tw" or reg = "hk" or reg = "hant")
                res = "zh-tw"
            else
                res = base
            end if
        else
            res = base
        end if
    else
        res = c
    end if
    if res = "" then res = "und"
    if m.langNormCache.Count() > 512 then m.langNormCache = {}
    m.langNormCache[s] = res
    return res
end function
function Lang_Variant(rawLang as string, labelHint = "" as string, extraHint = "" as string) as string
    base = Lang_Norm(rawLang)
    combined = LCase(labelHint + " " + extraHint)
    if combined.Trim() <> ""
        if m.langVarRe = invalid
            m.langVarRe = {
                ptBr: CreateObject("roRegex", "\b(pt-?br|pob|bra[zs]il(ian)?|dublado)\b", "i")
                ptPt: CreateObject("roRegex", "\b(pt-?pt|portugal|iberian|european\s*portuguese)\b", "i")
                es419: CreateObject("roRegex", "\b(es-?419|es-?la|latam|latin[oa]?|mexico|argentin)\b", "i")
                esEs: CreateObject("roRegex", "\b(es-?es|castellano|spain|españa)\b", "i")
                zhCn: CreateObject("roRegex", "\b(simplified|zh-?cn|zh-?hans|chs)\b", "i")
                zhTw: CreateObject("roRegex", "\b(traditional|zh-?tw|zh-?hk|zh-?hant|cht)\b", "i")
                zhCa: CreateObject("roRegex", "\b(cantonese|yue|zh-?ca)\b", "i")
                nPt: CreateObject("roRegex", "\b(portuguese|português|portugues)\b", "i")
                nEs: CreateObject("roRegex", "\b(spanish|español|espanol)\b", "i")
                nEn: CreateObject("roRegex", "\b(english|inglés|ingles)\b", "i")
                nFr: CreateObject("roRegex", "\b(french|français|francés|frances)\b", "i")
                nDe: CreateObject("roRegex", "\b(german|deutsch|alemán|aleman)\b", "i")
                nIt: CreateObject("roRegex", "\b(italian|italiano)\b", "i")
                nJa: CreateObject("roRegex", "\b(japanese|japonés|japones)\b", "i")
                nKo: CreateObject("roRegex", "\b(korean|coreano)\b", "i")
            }
        end if
        re = m.langVarRe
        if base = "pt" or base = "und"
            if re.ptBr.IsMatch(combined) then return "pt-br"
            if re.ptPt.IsMatch(combined) then return "pt-pt"
        end if
        if base = "es" or base = "und"
            if re.es419.IsMatch(combined) then return "es-419"
            if re.esEs.IsMatch(combined) then return "es-es"
        end if
        if base = "zh" or base = "und"
            if re.zhCn.IsMatch(combined) then return "zh-cn"
            if re.zhTw.IsMatch(combined) then return "zh-tw"
            if re.zhCa.IsMatch(combined) then return "zh-ca"
        end if
        if base = "und"
            if re.nPt.IsMatch(combined) then return "pt"
            if re.nEs.IsMatch(combined) then return "es"
            if re.nEn.IsMatch(combined) then return "en"
            if re.nFr.IsMatch(combined) then return "fr"
            if re.nDe.IsMatch(combined) then return "de"
            if re.nIt.IsMatch(combined) then return "it"
            if re.nJa.IsMatch(combined) then return "ja"
            if re.nKo.IsMatch(combined) then return "ko"
        end if
    end if
    return base
end function
function Lang_Base(code as string) as string
    c = LCase(code.Trim()).Replace("_", "-")
    if c = "" then return ""
    dash = Instr(1, c, "-")
    if dash > 0 then return Left(c, dash - 1)
    return c
end function
function Lang_Rank(code as string) as integer
    c = Lang_Norm(code)
    if c = "es-419" or c = "es" or c = "es-es" then return 0
    if c = "en" then return 1
    return 2
end function
function Lang_Iso3(code as string) as string
    c = Lang_Base(Lang_Norm(code))
    if c = "" or c = "system" or c = "device" or c = "none" or c = "off" or c = "original" or c = "forced" or c = "und" then return c
    map = { es: "spa", en: "eng", pt: "por", fr: "fre", it: "ita", de: "ger", ja: "jpn", ko: "kor", zh: "chi", ru: "rus", ar: "ara", hi: "hin", tr: "tur", pl: "pol", nl: "dut" }
    if map.DoesExist(c) then return map[c]
    return c
end function
function Lang_Device() as string
    locale = CreateObject("roDeviceInfo").GetCurrentLocale()
    return LCase(Left(Str_Of(locale), 2))
end function
function Lang_UiCode() as string
    if m.global <> invalid and m.global.hasField("uiLang")
        ui = LCase(Str_Of(m.global.uiLang).Trim())
        if ui <> "" and ui <> "auto" then return Lang_Norm(ui)
    end if
    return Lang_Norm(Lang_Device())
end function
function Lang_Resolve(code as string, original as string) as string
    c = LCase(code.Trim())
    if c = "system" or c = "device" then return Lang_Norm(Lang_Device())
    if c = "original" then return Lang_Norm(original)
    if c = "none" or c = "default" or c = "off" or c = "forced" or c = "" then return ""
    res = Lang_Norm(c)
    if res = "und" then return ""
    return res
end function
function Lang_MatchScore(trackLang as string, wanted as string) as integer
    a = Lang_Norm(trackLang)
    b = Lang_Norm(wanted)
    if a = "" or a = "und" or b = "" or b = "und" or b = "none" or b = "off" then return 0
    if a = b then return 3
    ba = Lang_Base(a)
    bb = Lang_Base(b)
    if ba <> bb then return 0
    if b = bb then return 2
    if a = ba then return 1
    return 0
end function
function Lang_Matches(trackLang as string, wanted as string) as boolean
    return Lang_MatchScore(trackLang, wanted) > 0
end function
function Sub_DetectFormat(rawFmt as string, url as string) as string
    f = UCase(rawFmt.Trim())
    if f = "SUBRIP" or f = "SRT" then return "SRT"
    if f = "WEBVTT" or f = "VTT" then return "VTT"
    if f = "ASS" or f = "SSA" then return UCase(f)
    low = LCase(url)
    q = Instr(1, low, "?")
    if q > 0 then low = Left(low, q - 1)
    if Right(low, 4) = ".vtt" then return "VTT"
    if Right(low, 4) = ".srt" then return "SRT"
    if Right(low, 4) = ".ass" then return "ASS"
    if Right(low, 4) = ".ssa" then return "SSA"
    return ""
end function
function Sub_DetectSdh(text as string) as boolean
    if text = "" then return false
    if m.subSdhRe = invalid then m.subSdhRe = CreateObject("roRegex", "(\b(sdh|sordos|closed\s*captions?)\b|[\[\(]\s*(cc|hi|sdh)\s*[\)\]]|hearing\s*imp)", "i")
    return m.subSdhRe.IsMatch(text)
end function
function Sub_DetectForced(text as string) as boolean
    if text = "" then return false
    if m.subForcedRe = invalid then m.subForcedRe = CreateObject("roRegex", "(\b(forced|forzado|forzados)\b|[\[\(]\s*forced\s*[\)\]])", "i")
    return m.subForcedRe.IsMatch(text)
end function
function Sub_UrlKey(url as string) as string
    u = url.Trim()
    h = Instr(1, u, "#")
    if h > 0 then u = Left(u, h - 1)
    return u
end function
function Trailer_Content(t as object) as object
    content = CreateObject("roSGNode", "ContentNode")
    content.url = t.url
    content.title = Str_Of(t.title)
    fmt = Str_Of(t.format)
    if fmt = "" then fmt = Stream_Format(t.url)
    if fmt <> "" then content.streamFormat = fmt
    if type(t.headers) = "roArray" and t.headers.Count() > 0 then content.HttpHeaders = t.headers
    if LCase(Left(t.url, 6)) = "https:"
        content.HttpSendClientCertificates = true
        content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    end if
    return content
end function
function Flag_Langs() as object
    return {
        MX: "Latino", AR: "Latino", CO: "Latino", CL: "Latino", PE: "Latino", VE: "Latino", EC: "Latino", UY: "Latino", BO: "Latino", PY: "Latino", GT: "Latino", CR: "Latino", PA: "Latino", DO: "Latino", PR: "Latino", CU: "Latino", HN: "Latino", SV: "Latino", NI: "Latino"
        ES: "Castellano", US: "English", GB: "English", CA: "English", AU: "English", IE: "English", NZ: "English"
        BR: "Português (BR)", PT: "Português", FR: "Français", IT: "Italiano", DE: "Deutsch", NL: "Nederlands", PL: "Polski", TR: "Türkçe", SE: "Svenska", NO: "Norsk", DK: "Dansk", FI: "Suomi"
        JP: "Japonés", KR: "Coreano", CN: "Chino", TW: "Chino", HK: "Chino", RU: "Ruso", UA: "Ucraniano", IN: "Hindi", TH: "Tailandés", VN: "Vietnamita", ID: "Indonesio", SA: "Árabe", AE: "Árabe", EG: "Árabe", IL: "Hebreo", GR: "Griego", HU: "Magyar", CZ: "Čeština", RO: "Română"
    }
end function
function Str_IsForeign(cp as integer) as boolean
    if cp < 1424 then return false
    if cp >= 7680 and cp <= 8191 then return false
    if cp < 8192 then return true
    if cp >= 11904 and cp <= 55215 then return true
    if cp >= 63744 and cp <= 64255 then return true
    if cp >= 65280 and cp <= 65519 then return true
    if cp >= 131072 and cp <= 196607 then return true
    return false
end function
function Str_Plain(text as string) as boolean
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(text)
    return ba.Count() = Len(text)
end function
function Str_HasForeign(text as string) as boolean
    if Str_Plain(text) then return false
    n = Len(text)
    for i = 1 to n
        cp = Asc(Mid(text, i, 1))
        if cp >= 55296 and cp <= 56319 and i < n
            low = Asc(Mid(text, i + 1, 1))
            if low >= 56320 and low <= 57343 then cp = 65536 + (cp - 55296) * 1024 + (low - 56320)
        end if
        if Str_IsForeign(cp) then return true
    end for
    return false
end function
function Str_Glyphs(text as string) as string
    if Str_Plain(text) then return text
    keep = { "8211": true, "8212": true, "8216": true, "8217": true, "8220": true, "8221": true, "8226": true, "8230": true }
    out = ""
    dirty = false
    flag = ""
    langs = invalid
    used = {}
    lower = LCase(text)
    n = Len(text)
    i = 1
    while i <= n
        cp = Asc(Mid(text, i, 1))
        if cp >= 55296 and cp <= 56319 and i < n
            low = Asc(Mid(text, i + 1, 1))
            if low >= 56320 and low <= 57343
                cp = 65536 + (cp - 55296) * 1024 + (low - 56320)
                i = i + 1
            end if
        end if
        if cp >= 127462 and cp <= 127487
            dirty = true
            flag = flag + Chr(65 + cp - 127462)
            if Len(flag) = 2
                if langs = invalid then langs = Flag_Langs()
                name = flag
                if langs.DoesExist(flag) then name = langs[flag]
                if not used.DoesExist(name) and Instr(1, lower, LCase(name)) = 0
                    used[name] = true
                    out = out + name
                end if
                flag = ""
            end if
        else
            if flag <> "" then flag = ""
            if (cp >= 8192 and not keep.DoesExist(cp.ToStr())) or Str_IsForeign(cp)
                dirty = true
            else
                out = out + Chr(cp)
            end if
        end if
        i = i + 1
    end while
    if not dirty then return text
    re = Re_Get("[ \t]{2,}", "")
    out = re.ReplaceAll(out, " ")
    edge = Re_Get("^[\s:|/,\-]+|[\s:|/,\-(]+$", "")
    return edge.ReplaceAll(out, "")
end function
function Str_CleanDeep(v as dynamic) as dynamic
    if IsStr(v)
        if Left(v, 4) = "http" or Left(v, 4) = "pkg:" then return v
        return Str_Glyphs(v)
    end if
    t = type(v)
    if t = "roArray"
        for i = 0 to v.Count() - 1
            v[i] = Str_CleanDeep(v[i])
        end for
    else if t = "roAssociativeArray"
        skip = { id: true, url: true, poster: true, logo: true, background: true, thumb: true, photo: true, image: true, imdb_id: true, trailerLocal: true, behaviorHints: true, links: true, videoId: true, slug: true }
        for each k in v
            if not skip.DoesExist(k) then v[k] = Str_CleanDeep(v[k])
        end for
    end if
    return v
end function
function Dbg_IsTask() as boolean
    if m.dbgIsTask <> invalid then return m.dbgIsTask
    m.dbgIsTask = false
    if m.top <> invalid
        try
            m.dbgIsTask = m.top.isSubtype("Task")
        catch e
            m.dbgIsTask = false
        end try
    end if
    return m.dbgIsTask
end function
sub Dbg_LogFile(msg as string)
    path = "cachefs:/nuvio_debug.log"
    if m.dbgWrites = invalid then m.dbgWrites = 0
    m.dbgWrites = m.dbgWrites + 1
    if m.dbgWrites mod 200 = 0 or Rnd(50) = 1
        old = ReadAsciiFile(path)
        if Len(old) > 262144 then WriteAsciiFile(path, Right(old, 131072))
    end if
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(msg + Chr(10))
    if not ba.AppendFile(path) then ba.WriteFile(path)
end sub
sub Dbg_Log(text as string)
    try
        d = CreateObject("roDateTime")
        d.ToLocalTime()
        msg = Right("0" + d.GetHours().ToStr(), 2) + ":" + Right("0" + d.GetMinutes().ToStr(), 2) + ":" + Right("0" + d.GetSeconds().ToStr(), 2) + " " + text
        print msg
        if Dbg_IsTask()
            Dbg_LogFile(msg)
            return
        end if
        if m.dbgBuf = invalid then m.dbgBuf = []
        m.dbgBuf.Push(msg)
        if m.dbgBuf.Count() > 120 then m.dbgBuf.Shift()
    catch e
        print "DBG LOG FAIL "; e.message
    end try
end sub
sub Perf_Log(name as string, t as object)
    ms = t.TotalMilliseconds()
    if ms >= 500 then Dbg_Log("slow " + name + " " + ms.ToStr() + "ms")
end sub
function Screen_Rect(mode as string, trim as boolean) as object
    r = { x: 0, y: 0, w: 1920, h: 1080 }
    if trim then r.h = r.h - 1
    return r
end function
function Screen_IsTv() as boolean
    return CreateObject("roDeviceInfo").GetModelType() = "TV"
end function
sub Screen_Apply(video as object, mode as string, trim as boolean)
    r = Screen_Rect(mode, trim)
    video.translation = [r.x, r.y]
    video.width = r.w
    video.height = r.h
end sub
function Screen_Mode(key as string) as string
    if m.screenModeOverride <> invalid and type(m.screenModeOverride) = "roAssociativeArray" and m.screenModeOverride.DoesExist(key)
        return Str_Of(m.screenModeOverride[key])
    end if
    sec = CreateObject("roRegistrySection", "nuviotv_screen")
    if sec.Exists(key) then return sec.Read(key)
    return "original"
end function
function Perf_Mode() as string
    v = invalid
    if m.perfModeOverride <> invalid then v = m.perfModeOverride
    if v = invalid or Str_Of(v) = "" then v = CreateObject("roRegistrySection", "nuviotv_perf").Read("mode")
    if v <> "light" and v <> "normal" then v = "auto"
    return v
end function
function Perf_Light() as boolean
    if m.perfLight <> invalid then return m.perfLight
    if App_Lite()
        m.perfLight = true
        return true
    end if
    mode = Perf_Mode()
    light = mode = "light"
    if mode = "auto"
        if m.perfAutoOverride = true
            light = true
        else
            light = CreateObject("roRegistrySection", "nuviotv_perf").Read("auto") = "1"
            if not light then light = LCase(Str_Of(CreateObject("roDeviceInfo").GetGraphicsPlatform())) = "directfb"
        end if
    end if
    m.perfLight = light
    return light
end function
function Perf_NormalizeOverride(v as dynamic) as string
    s = LCase(Str_Of(v).Trim())
    if s = "low" or s = "light" or s = "ligero" then return "low"
    if s = "mid" or s = "normal" then return "mid"
    if s = "high" or s = "alto" then return "high"
    return "auto"
end function
function Perf_NormalizeProfile(v as dynamic) as string
    s = LCase(Str_Of(v).Trim())
    if s = "low" or s = "mid" or s = "high" then return s
    return ""
end function
function Perf_ProfileOverride() as string
    v = invalid
    try
        if m.perfProfileOverride <> invalid then v = m.perfProfileOverride
    catch e
        v = invalid
    end try
    if v = invalid or Str_Of(v).Trim() = ""
        try
            v = CreateObject("roRegistrySection", "nuviotv_perf").Read("perfProfileOverride")
        catch e
            v = invalid
        end try
    end if
    return Perf_NormalizeOverride(v)
end function
function Perf_SafeInt(v as dynamic, fallback as integer) as integer
    if v = invalid then return fallback
    if IsStr(v)
        t = v.Trim()
        if t = "" then return fallback
        return ToInt(t, fallback)
    end if
    return ToInt(v, fallback)
end function
' GetChannelMemoryLimit devuelve un AA (Roku OS 13+) con maxForegroundMemory,
' maxBackgroundMemory y maxRokuManagedHeapMemory. Se acepta tambien un entero
' legado/mock. Si el valor parece venir en bytes (> 10 GB equiv) se pasa a KB.
function Perf_MemoryLimitKb(lim as dynamic) as integer
    if type(lim) = "roAssociativeArray"
        if lim.DoesExist("maxForegroundMemory")
            fg = Perf_MemoryLimitKb(lim.maxForegroundMemory)
            if fg > 0 then return fg
        end if
        if lim.DoesExist("maxRokuManagedHeapMemory")
            return Perf_MemoryLimitKb(lim.maxRokuManagedHeapMemory)
        end if
        return 0
    end if
    if lim <> invalid and GetInterface(lim, "ifLongInt") <> invalid
        if lim <= 0 then return 0
        if lim > 10485760& then return Int(lim / 1024&)
        return Int(lim)
    end if
    kb = Perf_SafeInt(lim, 0)
    if kb <= 0 then return 0
    if kb > 10485760 then return Int(kb / 1024)
    return kb
end function
' Clasificador canonico puro (compartido por DeviceProfile y tareas).
function Perf_ClassifySpec(spec as dynamic) as string
    if type(spec) <> "roAssociativeArray" then return "low"
    ov = Perf_NormalizeOverride(spec.override)
    if ov <> "auto" then return ov
    mode = LCase(Str_Of(spec.perfMode))
    if mode = "light" then return "low"
    if Bool_Of(spec.lite, false) then return "low"
    gfx = LCase(Str_Of(spec.gfx))
    ui = LCase(Str_Of(spec.ui))
    mem = Perf_SafeInt(spec.memLimitKb, 0)
    pct = Perf_SafeInt(spec.memPct, -1)
    lvl = LCase(Str_Of(spec.memLevel))
    detected = invalid
    glish = (gfx = "opengl" or gfx = "opengles" or gfx = "opengl es" or gfx = "opengl-es")
    if gfx = "directfb" then detected = "low"
    if ui = "sd" or ui = "hd" then detected = "low"
    if mem > 0 and mem < 92160 then detected = "low"
    if lvl = "low" or lvl = "critical" then detected = "low"
    if pct >= 92 then detected = "low"
    if detected = invalid
        if gfx = "" and ui = "" and mem <= 0 then detected = "low"
    end if
    if detected = invalid and glish and mem >= 184320 then detected = "high"
    if detected = invalid and glish then detected = "mid"
    if detected = invalid and mem >= 90000 then detected = "mid"
    if detected = invalid then detected = "low"
    if mode = "normal" and detected = "low" then return "mid"
    return detected
end function
' Deteccion basica sin codecs (disponible en Tasks y MainScene via UtilPure).
function Perf_DetectBasic() as object
    spec = { gfx: "", ui: "", memLimitKb: 0, memAvailKb: 0, memPct: -1, memLevel: "", perfMode: "auto", lite: false, override: "auto" }
    try
        m0 = Perf_Mode()
        if m0 <> invalid and Str_Of(m0) <> "" then spec.perfMode = Str_Of(m0)
    catch e
    end try
    try
        if App_Lite() then spec.lite = true
    catch e
    end try
    try
        di = CreateObject("roDeviceInfo")
        if di <> invalid
            gfx = di.GetGraphicsPlatform()
            if gfx <> invalid then spec.gfx = Str_Of(gfx)
            res = di.GetUIResolution()
            if type(res) = "roAssociativeArray" and res.name <> invalid then spec.ui = Str_Of(res.name)
            try
                lvl = di.GetGeneralMemoryLevel()
                if lvl <> invalid then spec.memLevel = Str_Of(lvl)
            catch e
            end try
        end if
    catch e
    end try
    try
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            spec.memLimitKb = Perf_MemoryLimitKb(mon.GetChannelMemoryLimit())
            avail = mon.GetChannelAvailableMemory()
            if avail <> invalid then spec.memAvailKb = Perf_SafeInt(avail, 0)
            pct = mon.GetMemoryLimitPercent()
            if pct <> invalid then spec.memPct = Perf_SafeInt(pct, -1)
        end if
    catch e
    end try
    spec.override = Perf_ProfileOverride()
    return spec
end function
' Perfil efectivo para tareas y presupuestos (sin depender de DeviceProfile.brs).
function Perf_Profile() as string
    p = invalid
    try
        if m.perfProfile <> invalid then p = Perf_NormalizeProfile(m.perfProfile)
    catch e
        p = invalid
    end try
    if p <> invalid and p <> "" then return p
    return Perf_ClassifySpec(Perf_DetectBasic())
end function
function Perf_Slots(n as integer) as integer
    if n < 1 then return 1
    p = Perf_Profile()
    if p = "low"
        k = Int(n / 2)
        if k < 2 then k = 2
        if k > n then k = n
        return k
    end if
    return n
end function
function Dbg_Mem() as string
    try
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            avail = mon.GetChannelAvailableMemory()
            if avail <> invalid then return " mem=" + Str_Any(avail) + "KB"
        end if
    catch e
        return ""
    end try
    return ""
end function
' ---- Diagnostico de red (Fase 6A): funciones puras compartidas por Task y UI ----
function NetDiag_Host(url as string) as string
    u = Str_Of(url).Trim()
    cut = Instr(1, u, "://")
    if cut > 0 then u = Mid(u, cut + 3)
    out = ""
    for i = 1 to Len(u)
        c = Mid(u, i, 1)
        if c = "/" or c = "?" or c = "#" or c = " " or Asc(c) = 9 or Asc(c) = 10 or Asc(c) = 13 then exit for
        out = out + c
    end for
    while true
        at = Instr(1, out, "@")
        if at <= 0 then exit while
        out = Mid(out, at + 1)
    end while
    colon = Instr(1, out, ":")
    if colon > 0 then out = Left(out, colon - 1)
    return LCase(out.Trim())
end function
function NetDiag_Mbps(bytes as longinteger, ms as longinteger) as double
    if bytes <= 0 or ms <= 0 then return 0.0
    return (bytes * 8.0) / (ms * 1000.0)
end function
function NetDiag_AvgMs(totalMs as integer, count as integer) as integer
    if count <= 0 or totalMs <= 0 then return 0
    return Int((totalMs * 1.0) / count + 0.5)
end function
function NetDiag_FmtMbps(mbps as double) as string
    if mbps < 0.0 then mbps = 0.0
    tenths = Int(mbps * 10.0 + 0.5)
    return Int(tenths / 10).ToStr() + "." + (tenths mod 10).ToStr() + " Mbps"
end function
function NetDiag_FmtMs(ms as integer) as string
    if ms < 0 then ms = 0
    return ms.ToStr() + " ms"
end function
function NetDiag_FmtBytes(bytes as longinteger) as string
    if bytes <= 0 then return "0 KB"
    if bytes >= 1048576& then
        tenths = Int((bytes * 10.0 / 1048576.0) + 0.5)
        return Int(tenths / 10).ToStr() + "." + (tenths mod 10).ToStr() + " MB"
    end if
    kb = Int((bytes * 1.0 / 1024.0) + 0.5)
    if kb < 1 then kb = 1
    return kb.ToStr() + " KB"
end function
function NetDiag_Range(cap as longinteger) as string
    if cap < 1& then cap = 1&
    return "bytes=0-" + (cap - 1&).ToStr()
end function
function NetDiag_Budget(profile as string) as object
    p = LCase(Str_Of(profile))
    if p = "low"
        return {
            profile: "low"
            internetBytes: 2097152&
            streamBytes: 2097152&
            latencyRounds: 2
            latencyTimeoutMs: 3000
            downloadTimeoutMs: 7000
            streamTimeoutMs: 8000
        }
    end if
    return {
        profile: "normal"
        internetBytes: 5242880&
        streamBytes: 4194304&
        latencyRounds: 3
        latencyTimeoutMs: 4000
        downloadTimeoutMs: 8000
        streamTimeoutMs: 9000
    }
end function
function NetDiag_HeaderSplit(line as string) as dynamic
    if not IsStr(line) then return invalid
    text = line.Trim()
    c = Instr(1, text, ":")
    if c <= 1 then return invalid
    name = Left(text, c - 1).Trim()
    value = Mid(text, c + 1).Trim()
    if name = "" or value = "" then return invalid
    return { name: name, value: value }
end function
function Layout_BackdropEnabled(prefs as dynamic) as boolean
    if type(prefs) <> "roAssociativeArray" then return false
    return Bool_Of(prefs.alwaysBackdropLogo, false)
end function

' ---------------------------------------------------------------------------
' Fase 6C: preferencias de audio y subtitulo por video y por perfil.
' Funciones puras (sin IO, red ni L) compartidas por Store, PlayerScreen y tests.
' ---------------------------------------------------------------------------
function Tp_MaxEntries() as integer
    return 300
end function
function Tp_GetField(obj as dynamic, names as object) as dynamic
    if type(obj) <> "roAssociativeArray" then return invalid
    if type(names) <> "roArray" then return invalid
    for each key in names
        if obj.DoesExist(key) and obj[key] <> invalid then return obj[key]
    end for
    return invalid
end function
function Tp_FirstText(obj as dynamic, names as object) as string
    if type(obj) <> "roAssociativeArray" then return ""
    if type(names) <> "roArray" then return ""
    for each key in names
        if obj.DoesExist(key) and obj[key] <> invalid
            text = Str_Of(obj[key]).Trim()
            if text <> "" then return text
        end if
    end for
    return ""
end function
function Tp_NormText(raw as dynamic) as string
    text = LCase(Str_Of(raw).Trim())
    if text = "" then return ""
    re = Re_Get("\s+", "")
    if re = invalid then return text
    return re.ReplaceAll(text, " ").Trim()
end function
function Tp_LangKey(raw as dynamic) as string
    text = Str_Of(raw).Trim()
    if text = "" then return ""
    norm = Lang_Norm(text)
    if norm = "und" or norm = "off" or norm = "none" or norm = "system" or norm = "device" or norm = "default" then return ""
    return norm
end function
function Tp_LangScore(a as string, b as string) as integer
    if a = "" or b = "" then return 0
    na = Lang_Norm(a)
    nb = Lang_Norm(b)
    if na = "" or nb = "" or na = "und" or nb = "und" then return 0
    if na = nb then return 3
    return Lang_MatchScore(na, nb)
end function
function Tp_ManualFlag(raw as object, fallback = true as boolean) as boolean
    if type(raw) <> "roAssociativeArray" then return fallback
    v = Tp_GetField(raw, ["manual", "m"])
    if v = invalid then return fallback
    return Bool_Of(v, fallback)
end function
function Tp_VideoKey(kind as string, videoId as string, metaId = "" as string, season = -1 as integer, episode = -1 as integer) as string
    k = LCase(kind.Trim())
    if k = "tv" or k = "anime" or k = "show" then k = "series"
    if k = "movie" or k = "film"
        id = videoId.Trim()
        if id = "" then id = metaId.Trim()
        if id = "" then return ""
        return "movie|" + id
    end if
    if season >= 0 and episode > 0
        mid = metaId.Trim()
        if mid = "" then mid = videoId.Trim()
        if mid = "" then return ""
        return "series|" + mid + "|s" + season.ToStr() + "|e" + episode.ToStr()
    end if
    id = videoId.Trim()
    if id = "" then id = metaId.Trim()
    if id = "" then return ""
    return "series|" + id
end function
function Tp_UrlBase(url as string) as string
    text = url.Trim()
    if text = "" then return ""
    q = Instr(1, text, "?")
    if q > 0 then text = Left(text, q - 1)
    h = Instr(1, text, "#")
    if h > 0 then text = Left(text, h - 1)
    return text
end function

' ---- Audio: captura, normalizacion y matching ----
function Tp_AudioCodecOf(t as dynamic) as string
    if type(t) <> "roAssociativeArray" then return ""
    text = LCase(Tp_FirstText(t, ["Format", "format", "Codec", "codec"]) + " " + Tp_FirstText(t, ["Description", "description", "Name", "name"]))
    if Instr(1, text, "truehd") > 0 or Instr(1, text, "mlp") > 0 then return "truehd"
    if Instr(1, text, "dts") > 0 then return "dts"
    if Instr(1, text, "eac3") > 0 or Instr(1, text, "e-ac-3") > 0 or Instr(1, text, "dd+") > 0 or Instr(1, text, "ddp") > 0 or Instr(1, text, "atmos") > 0 then return "eac3"
    if Instr(1, text, "ac3") > 0 or Instr(1, text, "ac-3") > 0 or Instr(1, text, "dolby digital") > 0 then return "ac3"
    if Instr(1, text, "flac") > 0 then return "flac"
    if Instr(1, text, "opus") > 0 then return "opus"
    if Instr(1, text, "vorbis") > 0 then return "vorbis"
    if Instr(1, text, "pcm") > 0 then return "pcm"
    return ""
end function
function Tp_AudioChannelsOf(t as dynamic) as string
    if type(t) <> "roAssociativeArray" then return ""
    raw = Tp_FirstText(t, ["Channels", "channels", "ChannelCount", "channelCount", "AudioChannels", "audioChannels"])
    if raw <> "" then return Tp_NormText(raw)
    text = LCase(Tp_FirstText(t, ["Description", "description", "Name", "name", "Title", "title"]))
    if text = "" then return ""
    re = Re_Get("(\b7\.1\b|\b5\.1\b|\b5\.0\b|\b2\.0\b|\bstereo\b|\bmono\b)", "i")
    if re = invalid then return ""
    found = re.Match(text)
    if found.Count() > 1 then return LCase(found[1])
    return ""
end function
function Tp_AudioTrackInfo(t as dynamic, index as integer) as object
    return {
        index: index
        lang: Tp_LangKey(Tp_FirstText(t, ["Language", "language", "lang", "Lang"]))
        name: Tp_NormText(Tp_FirstText(t, ["Name", "name", "Title", "title", "Description", "description", "TrackName", "trackName"]))
        codec: Tp_AudioCodecOf(t)
        channels: Tp_AudioChannelsOf(t)
        trackId: Tp_FirstText(t, ["Track", "track", "TrackId", "trackId"])
    }
end function
function Tp_NormalizeAudioPref(raw as dynamic) as dynamic
    if type(raw) <> "roAssociativeArray" then return invalid
    lang = Tp_LangKey(Tp_FirstText(raw, ["lang", "language", "l"]))
    name = Tp_NormText(Tp_FirstText(raw, ["name", "title", "n"]))
    codecRaw = Tp_FirstText(raw, ["codec", "format", "c"])
    codec = Tp_AudioCodecOf(raw)
    if codec = "" then codec = LCase(codecRaw)
    channels = Tp_NormText(Tp_FirstText(raw, ["channels", "channel", "ch"]))
    index = ToInt(Tp_GetField(raw, ["index", "idx", "i"]), -1)
    if lang = "" and name = "" and codec = "" and channels = "" and index < 0 then return invalid
    return {
        manual: Tp_ManualFlag(raw, true)
        lang: lang
        name: name
        codec: codec
        channels: channels
        index: index
    }
end function
function Tp_AudioPrefFromTrack(t as dynamic, index as integer) as dynamic
    if type(t) <> "roAssociativeArray" then return invalid
    info = Tp_AudioTrackInfo(t, index)
    return Tp_NormalizeAudioPref({
        manual: true
        lang: info.lang
        name: info.name
        codec: info.codec
        channels: info.channels
        index: info.index
    })
end function
function Tp_ScoreAudio(p as object, c as object) as object
    score = 0
    reason = ""
    if p.lang <> ""
        ls = Tp_LangScore(p.lang, c.lang)
        if ls <= 0 then return { score: 0, reason: "" }
        score = score + ls * 10
        reason = "lang"
    else
        score = 5
    end if
    nameMatch = false
    if p.name <> "" and c.name <> ""
        if p.name = c.name
            nameMatch = true
        else
            return { score: 0, reason: "" }
        end if
    end if
    if nameMatch
        score = score + 1000
        reason = "name"
    end if
    codecMatch = false
    if p.codec <> "" and c.codec <> ""
        if p.codec = c.codec
            codecMatch = true
        else if not nameMatch
            return { score: 0, reason: "" }
        end if
    end if
    if codecMatch
        score = score + 200
        if reason = "" then reason = "codec"
    end if
    chMatch = false
    if p.channels <> "" and c.channels <> ""
        if p.channels = c.channels
            chMatch = true
        else if not nameMatch and not codecMatch
            return { score: 0, reason: "" }
        end if
    end if
    if chMatch then score = score + 80
    if p.name <> "" or p.codec <> "" or p.channels <> ""
        if not (nameMatch or codecMatch or chMatch)
            if c.name = "" and c.codec = "" and c.channels = ""
                score = score + 20
                if reason = "" then reason = "lang"
            else
                return { score: 0, reason: "" }
            end if
        end if
    else if p.lang = ""
        score = 10
        reason = "index"
    end if
    if p.index >= 0 and c.index = p.index then score = score + 3
    return { score: score, reason: reason }
end function
function Tp_MatchAudio(prefRaw as dynamic, tracks as dynamic) as object
    p = Tp_NormalizeAudioPref(prefRaw)
    if p = invalid then return { matched: false, index: -1, reason: "no_pref", trackId: "" }
    if type(tracks) <> "roArray" or tracks.Count() = 0 then return { matched: false, index: -1, reason: "no_tracks", trackId: "" }
    bestScore = 0
    bestIdx = -1
    bestReason = ""
    bestTrack = invalid
    ties = []
    for i = 0 to tracks.Count() - 1
        c = Tp_AudioTrackInfo(tracks[i], i)
        s = Tp_ScoreAudio(p, c)
        if s.score > bestScore
            bestScore = s.score
            bestIdx = i
            bestReason = s.reason
            bestTrack = c
            ties = [i]
        else if s.score = bestScore and s.score > 0
            ties.Push(i)
        end if
    end for
    if bestScore <= 0 or bestIdx < 0 then return { matched: false, index: -1, reason: "missing", trackId: "" }
    if ties.Count() > 1
        chosen = -1
        for each idx in ties
            if idx = p.index then chosen = idx
        end for
        if chosen < 0 then return { matched: false, index: -1, reason: "ambiguous", trackId: "" }
        bestIdx = chosen
        bestTrack = Tp_AudioTrackInfo(tracks[chosen], chosen)
        bestReason = "index"
    end if
    if bestReason = "" then bestReason = "index"
    return { matched: true, index: bestIdx, reason: bestReason, trackId: Str_Of(bestTrack.trackId) }
end function
function Tp_AudioRestoreAction(prefRaw as dynamic, tracks as dynamic, state as dynamic) as object
    ctx = {}
    if type(state) = "roAssociativeArray" then ctx = state
    if Bool_Of(ctx.manualChosen, false) then return { action: "skip", index: -1, reason: "manual" }
    if Bool_Of(ctx.done, false) then return { action: "skip", index: -1, reason: "done" }
    p = Tp_NormalizeAudioPref(prefRaw)
    if p = invalid then return { action: "auto", index: -1, reason: "no_pref" }
    if type(tracks) <> "roArray" or tracks.Count() = 0 then return { action: "wait", index: -1, reason: "no_tracks" }
    res = Tp_MatchAudio(p, tracks)
    if Bool_Of(res.matched, false) then return { action: "select", index: ToInt(res.index, -1), reason: Str_Of(res.reason) }
    return { action: "auto", index: -1, reason: Str_Of(res.reason) }
end function

' ---- Subtitulos: captura, normalizacion y matching ----
function Tp_SubPrefOff() as object
    return { type: "off", manual: true }
end function
function Tp_SubCodecOf(item as dynamic) as string
    if type(item) <> "roAssociativeArray" then return ""
    explicit = LCase(Tp_FirstText(item, ["format", "Format", "codec", "Codec", "SubFormat", "subformat"]))
    if explicit <> "" then return explicit
    hay = LCase(Tp_FirstText(item, ["release", "name", "title", "label", "trackName"]))
    if hay = "" then return ""
    for each code in ["pgs", "vobsub", "hdmv", "srt", "vtt", "ass", "ssa", "tx3g", "wvtt"]
        if Instr(1, hay, code) > 0 then return code
    end for
    return ""
end function
function Tp_SubPrefInternal(item as dynamic, index as integer, embMode = "" as string) as dynamic
    if type(item) <> "roAssociativeArray" then return invalid
    lang = Tp_LangKey(Tp_FirstText(item, ["langKey", "language", "lang", "Language"]))
    name = Tp_NormText(Tp_FirstText(item, ["release", "name", "title"]))
    if name = "" then name = Tp_NormText(Tp_FirstText(item, ["trackName"]))
    codec = Tp_SubCodecOf(item)
    mode = LCase(Str_Of(embMode).Trim())
    if mode <> "own" and mode <> "native" then mode = ""
    if lang = "" and name = "" and codec = "" and index < 0 then return invalid
    return {
        type: "internal"
        manual: true
        lang: lang
        name: name
        codec: codec
        index: index
        embMode: mode
        forced: Bool_Of(Tp_GetField(item, ["forced"]), false)
        sdh: Bool_Of(Tp_GetField(item, ["sdh"]), false)
    }
end function
function Tp_SubPrefExternal(item as dynamic, index as integer) as dynamic
    if type(item) <> "roAssociativeArray" then return invalid
    urlRaw = Tp_FirstText(item, ["url", "URL"])
    if urlRaw = "" then return invalid
    url = Sub_UrlKey(urlRaw)
    if url = "" then return invalid
    return {
        type: "external"
        manual: true
        url: url
        lang: Tp_LangKey(Tp_FirstText(item, ["langKey", "language", "lang", "Language"]))
        name: Tp_NormText(Tp_FirstText(item, ["release", "name", "title"]))
        addon: Tp_NormText(Tp_FirstText(item, ["provider", "addon", "addonName"]))
        source: LCase(Str_Of(Tp_FirstText(item, ["sourceType", "source", "src"])).Trim())
        codec: Tp_SubCodecOf(item)
        index: index
    }
end function
function Tp_SubPrefFromSelected(items as dynamic, url as string, embMode = "" as string) as dynamic
    target = Str_Of(url).Trim()
    if target = "" then return invalid
    targetKey = Sub_UrlKey(target)
    if type(items) = "roArray"
        iIdx = 0
        eIdx = 0
        for each item in items
            if type(item) <> "roAssociativeArray"
                continue for
            end if
            st = LCase(Str_Of(Tp_GetField(item, ["sourceType", "source"])).Trim())
            rawUrl = Tp_FirstText(item, ["url", "URL"])
            trackName = Tp_FirstText(item, ["trackName"])
            isMatch = (rawUrl <> "" and (rawUrl = target or Sub_UrlKey(rawUrl) = targetKey)) or (trackName <> "" and (trackName = target or Sub_UrlKey(trackName) = targetKey))
            if st = "internal"
                if isMatch then return Tp_SubPrefInternal(item, iIdx, embMode)
                iIdx = iIdx + 1
            else
                if isMatch then return Tp_SubPrefExternal(item, eIdx)
                eIdx = eIdx + 1
            end if
        end for
    end if
    if Left(LCase(target), 4) = "http" then return Tp_SubPrefExternal({ url: target }, 0)
    return invalid
end function
function Tp_NormalizeSubPref(raw as dynamic) as dynamic
    if type(raw) <> "roAssociativeArray" then return invalid
    typ = LCase(Str_Of(Tp_GetField(raw, ["type", "kind", "k"])).Trim())
    manual = Tp_ManualFlag(raw, true)
    if typ = "off" or typ = "disabled" or typ = "none" then return { type: "off", manual: manual }
    if typ = "integrated" or typ = "embedded" then typ = "internal"
    if typ = "addon" or typ = "url" then typ = "external"
    if typ = "internal"
        lang = Tp_LangKey(Tp_FirstText(raw, ["lang", "language", "l"]))
        name = Tp_NormText(Tp_FirstText(raw, ["name", "title", "n"]))
        if name = "" then name = Tp_NormText(Tp_FirstText(raw, ["trackName"]))
        codec = LCase(Tp_FirstText(raw, ["codec", "format", "c"]))
        index = ToInt(Tp_GetField(raw, ["index", "idx", "i"]), -1)
        mode = LCase(Tp_FirstText(raw, ["embMode", "mode", "e"]))
        if mode <> "own" and mode <> "native" then mode = ""
        if lang = "" and name = "" and codec = "" and index < 0 then return invalid
        return {
            type: "internal"
            manual: manual
            lang: lang
            name: name
            codec: codec
            index: index
            embMode: mode
            forced: Bool_Of(Tp_GetField(raw, ["forced", "f"]), false)
            sdh: Bool_Of(Tp_GetField(raw, ["sdh", "h"]), false)
        }
    end if
    if typ = "external"
        url = Sub_UrlKey(Tp_FirstText(raw, ["url", "u"]))
        if url = "" then return invalid
        return {
            type: "external"
            manual: manual
            url: url
            lang: Tp_LangKey(Tp_FirstText(raw, ["lang", "language", "l"]))
            name: Tp_NormText(Tp_FirstText(raw, ["name", "title", "n"]))
            addon: Tp_NormText(Tp_FirstText(raw, ["addon", "provider", "d"]))
            source: LCase(Tp_FirstText(raw, ["source", "sourceType", "s"]))
            codec: LCase(Tp_FirstText(raw, ["codec", "format", "c"]))
            index: ToInt(Tp_GetField(raw, ["index", "idx", "i"]), -1)
        }
    end if
    return invalid
end function
function Tp_SubCandidate(item as object, idx as integer, isInternal as boolean) as object
    st = LCase(Str_Of(Tp_GetField(item, ["sourceType", "source"])).Trim())
    lang = Tp_LangKey(Tp_FirstText(item, ["langKey", "language", "lang", "Language"]))
    name = Tp_NormText(Tp_FirstText(item, ["release", "name", "title"]))
    if name = "" then name = Tp_NormText(Tp_FirstText(item, ["trackName"]))
    rawUrl = Tp_FirstText(item, ["url", "URL"])
    trackName = Tp_FirstText(item, ["trackName"])
    if rawUrl = "" then rawUrl = trackName
    return {
        index: idx
        source: st
        internal: isInternal
        lang: lang
        name: name
        codec: Tp_SubCodecOf(item)
        url: rawUrl
        urlKey: Sub_UrlKey(rawUrl)
        urlBase: Tp_UrlBase(Sub_UrlKey(rawUrl))
        addon: Tp_NormText(Tp_FirstText(item, ["provider", "addon", "addonName"]))
        forced: Bool_Of(Tp_GetField(item, ["forced"]), false)
        sdh: Bool_Of(Tp_GetField(item, ["sdh"]), false)
    }
end function
function Tp_ScoreInternalSub(p as object, c as object) as object
    score = 0
    reason = ""
    if p.lang <> ""
        ls = Tp_LangScore(p.lang, c.lang)
        if ls <= 0 then return { score: 0, reason: "" }
        score = score + ls * 10
        reason = "lang"
    else
        score = 5
    end if
    nameMatch = false
    if p.name <> "" and c.name <> ""
        if p.name = c.name
            nameMatch = true
        else
            return { score: 0, reason: "" }
        end if
    end if
    if nameMatch
        score = score + 1000
        reason = "name"
    end if
    codecMatch = false
    if p.codec <> "" and c.codec <> ""
        if p.codec = c.codec
            codecMatch = true
        else if not nameMatch
            return { score: 0, reason: "" }
        end if
    end if
    if codecMatch
        score = score + 200
        if reason = "" then reason = "codec"
    end if
    if p.name <> "" or p.codec <> ""
        if not (nameMatch or codecMatch)
            if c.name = "" and c.codec = ""
                score = score + 20
                if reason = "" then reason = "lang"
            else
                return { score: 0, reason: "" }
            end if
        end if
    else if p.lang = ""
        score = 10
        reason = "index"
    end if
    if p.index >= 0 and c.index = p.index then score = score + 3
    return { score: score, reason: reason }
end function
function Tp_ScoreExternalSub(p as object, c as object) as object
    pUrlKey = Sub_UrlKey(Str_Of(p.url))
    pUrlBase = Tp_UrlBase(pUrlKey)
    urlMatch = false
    urlBaseMatch = false
    nameMatch = false
    if pUrlKey <> "" and c.urlKey = pUrlKey
        urlMatch = true
    else if pUrlBase <> "" and c.urlBase = pUrlBase
        urlBaseMatch = true
    else
        if p.name <> "" and c.name <> "" and p.name = c.name
            nameMatch = true
        else
            return { score: 0, reason: "" }
        end if
    end if
    if not urlMatch
        if p.lang <> "" and c.lang <> "" and Tp_LangScore(p.lang, c.lang) <= 0
            return { score: 0, reason: "" }
        end if
        if urlBaseMatch and p.name <> "" and c.name <> "" and p.name <> c.name
            return { score: 0, reason: "" }
        end if
    end if
    score = 0
    reason = ""
    if urlMatch
        score = 1000
        reason = "url"
    else if urlBaseMatch
        score = 800
        if p.name <> "" and c.name <> "" and p.name = c.name then score = score + 50
        reason = "url_base"
    else if nameMatch
        score = 600
        reason = "name"
    end if
    if p.lang <> "" and c.lang <> ""
        ls = Tp_LangScore(p.lang, c.lang)
        if ls > 0 then score = score + ls * 10
    end if
    if p.addon <> "" and c.addon <> "" and p.addon = c.addon then score = score + 30
    if p.codec <> "" and c.codec <> "" and p.codec = c.codec then score = score + 10
    if p.index >= 0 and c.index = p.index then score = score + 3
    return { score: score, reason: reason }
end function
function Tp_MatchSubtitle(prefRaw as dynamic, items as dynamic) as object
    p = Tp_NormalizeSubPref(prefRaw)
    if p = invalid then return { matched: false, index: -1, sourceIndex: -1, url: "", type: "", reason: "no_pref" }
    if type(items) <> "roArray" or items.Count() = 0 then return { matched: false, index: -1, sourceIndex: -1, url: "", type: Str_Of(p.type), reason: "no_items" }
    wantInternal = Str_Of(p.type) = "internal"
    bestScore = 0
    bestIndex = -1
    bestSourceIndex = -1
    bestReason = ""
    bestCand = invalid
    tieItems = []
    tieSource = []
    tieReason = []
    iIdx = 0
    eIdx = 0
    for i = 0 to items.Count() - 1
        item = items[i]
        if type(item) <> "roAssociativeArray"
            continue for
        end if
        st = LCase(Str_Of(Tp_GetField(item, ["sourceType", "source"])).Trim())
        isInternal = (st = "internal")
        sourceIdx = eIdx
        if isInternal
            sourceIdx = iIdx
            iIdx = iIdx + 1
        else
            eIdx = eIdx + 1
        end if
        if isInternal <> wantInternal then continue for
        c = Tp_SubCandidate(item, sourceIdx, isInternal)
        if wantInternal
            c.name = Tp_NormText(Tp_FirstText(item, ["release", "name", "title"]))
            if c.name = "" then c.name = Tp_NormText(Tp_FirstText(item, ["trackName"]))
        end if
        scoreRes = invalid
        if wantInternal
            scoreRes = Tp_ScoreInternalSub(p, c)
        else
            scoreRes = Tp_ScoreExternalSub(p, c)
        end if
        if scoreRes.score > bestScore
            bestScore = scoreRes.score
            bestIndex = i
            bestSourceIndex = sourceIdx
            bestReason = scoreRes.reason
            bestCand = c
            tieItems = [i]
            tieSource = [sourceIdx]
            tieReason = [scoreRes.reason]
        else if scoreRes.score = bestScore and scoreRes.score > 0
            tieItems.Push(i)
            tieSource.Push(sourceIdx)
            tieReason.Push(scoreRes.reason)
        end if
    end for
    if bestScore <= 0 or bestIndex < 0 then return { matched: false, index: -1, sourceIndex: -1, url: "", type: Str_Of(p.type), reason: "missing" }
    if tieItems.Count() > 1
        chosenTie = -1
        for ti = 0 to tieItems.Count() - 1
            if tieSource[ti] = p.index then chosenTie = ti
        end for
        if chosenTie < 0 then return { matched: false, index: -1, sourceIndex: -1, url: "", type: Str_Of(p.type), reason: "ambiguous" }
        itemAt = tieItems[chosenTie]
        srcAt = tieSource[chosenTie]
        cAt = Tp_SubCandidate(items[itemAt], srcAt, wantInternal)
        if wantInternal
            cAt.name = Tp_NormText(Tp_FirstText(items[itemAt], ["release", "name", "title"]))
            if cAt.name = "" then cAt.name = Tp_NormText(Tp_FirstText(items[itemAt], ["trackName"]))
        end if
        return {
            matched: true
            index: itemAt
            sourceIndex: srcAt
            url: Str_Of(cAt.url)
            type: Str_Of(p.type)
            reason: "index"
        }
    end if
    if bestCand = invalid then return { matched: false, index: -1, sourceIndex: -1, url: "", type: Str_Of(p.type), reason: "missing" }
    return {
        matched: true
        index: bestIndex
        sourceIndex: bestSourceIndex
        url: Str_Of(bestCand.url)
        type: Str_Of(p.type)
        reason: bestReason
    }
end function
function Tp_SubRestoreAction(prefRaw as dynamic, items as dynamic, state as dynamic) as object
    ctx = {}
    if type(state) = "roAssociativeArray" then ctx = state
    if Bool_Of(ctx.manualChosen, false) then return { action: "skip", url: "", type: "", reason: "manual" }
    if Bool_Of(ctx.done, false) then return { action: "skip", url: "", type: "", reason: "done" }
    p = Tp_NormalizeSubPref(prefRaw)
    if p = invalid then return { action: "none", url: "", type: "", reason: "no_pref" }
    typ = Str_Of(p.type)
    if typ = "off" then return { action: "off", url: "", type: "off", reason: "saved_off" }
    if typ = "internal"
        if not Bool_Of(ctx.internalReady, true) then return { action: "wait", url: "", type: "internal", reason: "internal_not_ready" }
        res = Tp_MatchSubtitle(p, items)
        if Bool_Of(res.matched, false) then return { action: "select", url: Str_Of(res.url), type: "internal", reason: Str_Of(res.reason) }
        rReason = Str_Of(res.reason)
        if rReason = "" then rReason = "missing"
        return { action: "fallback", url: "", type: "internal", reason: rReason }
    end if
    if typ = "external"
        res = Tp_MatchSubtitle(p, items)
        if Bool_Of(res.matched, false) then return { action: "select", url: Str_Of(res.url), type: "external", reason: Str_Of(res.reason) }
        if not Bool_Of(ctx.extraLoaded, true) then return { action: "wait", url: "", type: "external", reason: "extra_not_loaded" }
        rReason = Str_Of(res.reason)
        if rReason = "" then rReason = "missing"
        return { action: "fallback", url: "", type: "external", reason: rReason }
    end if
    return { action: "fallback", url: "", type: typ, reason: "unknown_type" }
end function

' ---- Persistencia pura: mapa por perfil, poda LRU/FIFO y limpieza ----
function Tp_SanitizeEntry(raw as dynamic) as dynamic
    if type(raw) <> "roAssociativeArray" then return invalid
    entry = { updatedAt: ToInt(Tp_GetField(raw, ["updatedAt", "t"]), 0) }
    hasData = false
    subRaw = Tp_GetField(raw, ["subtitle", "sub", "s"])
    if subRaw <> invalid
        subNorm = Tp_NormalizeSubPref(subRaw)
        if subNorm <> invalid
            entry.subtitle = subNorm
            hasData = true
        end if
    end if
    audioRaw = Tp_GetField(raw, ["audio", "a"])
    if audioRaw <> invalid
        audioNorm = Tp_NormalizeAudioPref(audioRaw)
        if audioNorm <> invalid
            entry.audio = audioNorm
            hasData = true
        end if
    end if
    if not hasData then return invalid
    return entry
end function
function Tp_SanitizeMap(raw as dynamic) as object
    out = {}
    if type(raw) <> "roAssociativeArray" then return out
    for each k in raw.Keys()
        key = Str_Of(k).Trim()
        if key = "" then continue for
        entry = Tp_SanitizeEntry(raw[k])
        if entry <> invalid then out[key] = entry
    end for
    return out
end function
function Tp_CopyEntry(entry as object) as object
    out = { updatedAt: ToInt(Tp_GetField(entry, ["updatedAt", "t"]), 0) }
    if type(entry) = "roAssociativeArray"
        if entry.DoesExist("subtitle") then out.subtitle = entry.subtitle
        if entry.DoesExist("audio") then out.audio = entry.audio
    end if
    return out
end function
function Tp_GetPref(map as dynamic, videoKey as string, kind as string) as dynamic
    if type(map) <> "roAssociativeArray" then return invalid
    key = Str_Of(videoKey).Trim()
    if key = "" then return invalid
    if not map.DoesExist(key) then return invalid
    entry = map[key]
    if type(entry) <> "roAssociativeArray" then return invalid
    k = LCase(Str_Of(kind).Trim())
    if k = "audio"
        if not entry.DoesExist("audio") then return invalid
        return Tp_NormalizeAudioPref(entry.audio)
    end if
    if k = "subtitle" or k = "sub"
        if not entry.DoesExist("subtitle") then return invalid
        return Tp_NormalizeSubPref(entry.subtitle)
    end if
    return invalid
end function
function Tp_SetPref(map as dynamic, videoKey as string, kind as string, prefRaw as dynamic, now = 0 as integer, maxEntries = 0 as integer, manual = true as boolean) as object
    out = Tp_SanitizeMap(map)
    if not manual then return out
    key = Str_Of(videoKey).Trim()
    if key = "" then return out
    k = LCase(Str_Of(kind).Trim())
    pref = invalid
    if k = "audio"
        pref = Tp_NormalizeAudioPref(prefRaw)
    else if k = "subtitle" or k = "sub"
        k = "subtitle"
        pref = Tp_NormalizeSubPref(prefRaw)
    else
        return out
    end if
    if pref = invalid then return out
    if not Tp_ManualFlag(pref, true) then return out
    pref.manual = true
    entry = { updatedAt: ToInt(now, 0) }
    if out.DoesExist(key) and type(out[key]) = "roAssociativeArray"
        old = out[key]
        if old.DoesExist("subtitle") then entry.subtitle = old.subtitle
        if old.DoesExist("audio") then entry.audio = old.audio
    end if
    if k = "audio" then entry.audio = pref else entry.subtitle = pref
    out[key] = entry
    limit = ToInt(maxEntries, 0)
    if limit <= 0 then limit = Tp_MaxEntries()
    while out.Count() > limit
        oldestKey = ""
        oldestAt = 2147483647
        for each ek in out.Keys()
            at = 0
            if type(out[ek]) = "roAssociativeArray" then at = ToInt(Tp_GetField(out[ek], ["updatedAt", "t"]), 0)
            if at < oldestAt or (at = oldestAt and (oldestKey = "" or Str_Of(ek) < oldestKey))
                oldestAt = at
                oldestKey = Str_Of(ek)
            end if
        end for
        if oldestKey = "" then exit while
        out.Delete(oldestKey)
    end while
    return out
end function
function Tp_ForgetPref(map as dynamic, videoKey as string, kind = "" as string) as object
    out = Tp_SanitizeMap(map)
    key = Str_Of(videoKey).Trim()
    if key = "" or not out.DoesExist(key) then return out
    k = LCase(Str_Of(kind).Trim())
    if k = "" or k = "all" or k = "both"
        out.Delete(key)
        return out
    end if
    entry = out[key]
    if type(entry) <> "roAssociativeArray" then
        out.Delete(key)
        return out
    end if
    if k = "audio" and entry.DoesExist("audio") then entry.Delete("audio")
    if (k = "subtitle" or k = "sub") and entry.DoesExist("subtitle") then entry.Delete("subtitle")
    if not entry.DoesExist("audio") and not entry.DoesExist("subtitle") then out.Delete(key)
    return out
end function
function Tp_Serialize(map as dynamic) as string
    return FormatJson(Tp_SanitizeMap(map))
end function
function Tp_Deserialize(text as dynamic) as object
    if not IsStr(text) then return {}
    raw = Str_Of(text)
    if raw.Trim() = "" then return {}
    parsed = invalid
    try
        parsed = ParseJson(raw)
    catch e
        return {}
    end try
    return Tp_SanitizeMap(parsed)
end function

' =============================================================================
' Dialogo "¿Sigues viendo?" (Fase 6E) - helpers puros sin dependencias UI/IO
' =============================================================================

function Still_CountdownSec() as integer
    return 60
end function

function Still_IsResetKey(key as string) as boolean
    k = LCase(Str_Of(key).Trim())
    return k = "left" or k = "right" or k = "up" or k = "down" or k = "ok" or k = "back"
end function

function Still_NextLeft(left as integer, key as string) as integer
    if Still_IsResetKey(key) then return Still_CountdownSec()
    if left < 0 then return 0
    return left
end function

function Still_Tick(left as integer) as object
    if left <= 0 then return { left: 0, timedOut: false }
    nxt = left - 1
    return { left: nxt, timedOut: nxt = 0 }
end function

function Still_ShouldShow(stillWatching as boolean, alreadyOn as boolean) as boolean
    return stillWatching and not alreadyOn
end function

function Still_KeyAction(key as string, index as integer, left as integer) as object
    k = LCase(Str_Of(key).Trim())
    reset = Still_IsResetKey(k)
    nextLeft = Still_NextLeft(left, k)
    nextIndex = index
    action = "none"
    reason = ""
    if k = "left"
        nextIndex = 0
        action = "paint"
    else if k = "right"
        nextIndex = 1
        action = "paint"
    else if k = "up" or k = "down"
        action = "paint"
    else if k = "ok"
        if index = 0 then action = "chooseYes" else action = "chooseNo"
        reason = "ok"
    else if k = "back"
        action = "chooseNo"
        reason = "back"
    end if
    return { left: nextLeft, index: nextIndex, action: action, reason: reason, reset: reset }
end function
