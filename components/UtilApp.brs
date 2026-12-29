' UtilApp.brs - funciones de utilidad que dependen de I18n (L) y de UtilPure.
' Requiere incluir I18n.brs y UtilPure.brs en el mismo scope XML.
function TypeLabel(kind as string) as string
    k = LCase(kind)
    if k = "movie" then return L("Película")
    if k = "series" then return L("Serie")
    if k = "anime" then return "Anime"
    if k = "tv" then return L("TV en vivo")
    if k = "channel" then return L("Canal")
    if k = "" then return ""
    return UCase(Left(kind, 1)) + Mid(kind, 2)
end function
function TypePlural(kind as string) as string
    k = LCase(kind)
    if k = "movie" then return L("Películas")
    if k = "series" then return "Series"
    if k = "anime" then return "Anime"
    if k = "tv" then return L("TV en vivo")
    if k = "channel" then return L("Canales")
    return TypeLabel(kind)
end function
function Device_AudioSummary() as string
    caps = Device_Audio()
    if type(caps) <> "roAssociativeArray" then caps = {}
    names = [["multi", "5.1"], ["ac3", "Dolby Digital"], ["eac3", "Dolby Digital Plus"], ["dts", "DTS"], ["truehd", "TrueHD"]]
    yes = [L("Estéreo")]
    no = []
    for each n in names
        if Bool_Of(caps[n[0]], false) then yes.Push(n[1]) else no.Push(n[1])
    end for
    text = L("Sí: ") + yes.Join(", ")
    if no.Count() > 0 then text = text + "  ·  " + L("No: ") + no.Join(", ")
    return text
end function
function Device_Summary() as string
    info = CreateObject("roDeviceInfo")
    res = info.GetUIResolution()
    ui = ""
    if type(res) = "roAssociativeArray" then ui = Str_Of(res.name)
    hevc = L("No")
    if Device_CanHevc() then hevc = L("Sí")
    dv = L("No")
    if Device_CanDV() then dv = L("Sí")
    free = CreateObject("roRegistry").GetSpaceAvailable()
    return L("Espacio libre: ") + free.ToStr() + " bytes  ·  Roku " + Str_Of(info.GetModelDisplayName()) + " (" + Str_Of(info.GetModel()) + ")  ·  " + Str_Of(info.GetVideoMode()) + "  ·  UI " + ui + "  ·  HEVC: " + hevc + "  ·  Dolby Vision: " + dv + "  ·  profile=" + Perf_Profile() + " (" + Perf_ProfileOverride() + ")"
end function
function Lang_Name(code as string) as string
    norm = Lang_Norm(code)
    if norm = "" or norm = "und" then return L("Desconocido")
    names = {
        es: L("Español"), "es-419": L("Español (Latino)"), "es-es": L("Español (España)")
        en: L("Inglés")
        pt: L("Portugués"), "pt-br": L("Portugués (Brasil)"), "pt-pt": L("Portugués (Portugal)")
        fr: L("Francés"), it: L("Italiano"), de: L("Alemán")
        ja: L("Japonés"), ko: L("Coreano")
        zh: L("Chino"), "zh-cn": L("Chino (Simplificado)"), "zh-tw": L("Chino (Tradicional)"), "zh-ca": L("Chino (Cantonés)")
        ru: L("Ruso"), ar: L("Árabe"), hi: "Hindi", tr: L("Turco"), pl: L("Polaco")
        nl: L("Neerlandés"), sv: L("Sueco"), no: L("Noruego"), da: L("Danés"), fi: L("Finlandés")
        el: L("Griego"), cs: L("Checo"), hu: L("Húngaro"), ro: L("Rumano")
        th: L("Tailandés"), vi: L("Vietnamita"), id: L("Indonesio"), ms: L("Malayo"), uk: L("Ucraniano")
        bg: L("Búlgaro"), hr: L("Croata"), sr: L("Serbio"), "sr-me": L("Serbio (Montenegro)")
        sk: L("Eslovaco"), sl: L("Esloveno"), he: L("Hebreo"), fa: L("Persa")
        ca: L("Catalán"), eu: L("Euskera"), gl: L("Gallego")
    }
    if names.DoesExist(norm) then return names[norm]
    known = Lang_CatalogName(norm)
    if known = "" then known = Lang_CatalogName(Lang_Base(norm))
    if known <> "" then return known
    return UCase(code)
end function
function Fmt_Clock(dt as object) as string
    h = dt.GetHours()
    mins = dt.GetMinutes()
    if m.global <> invalid and m.global.hasField("clock24") and m.global.clock24 = true
        return Right("0" + h.ToStr(), 2) + ":" + Right("0" + mins.ToStr(), 2)
    end if
    suffix = L("a. m.")
    if h >= 12 then suffix = L("p. m.")
    h = h mod 12
    if h = 0 then h = 12
    mm = mins.ToStr()
    if mins < 10 then mm = "0" + mm
    return h.ToStr() + ":" + mm + " " + suffix
end function
function Sub_FormatLabel(item as object) as string
    parts = [Lang_Name(Str_Of(item.langKey))]
    prov = Str_Of(item.provider)
    rel = Str_Of(item.release)
    if rel <> ""
        parts.Push(rel)
    else if prov <> ""
        parts.Push(prov)
    end if
    tags = []
    if item.forced = true then tags.Push(L("Forzados"))
    if item.sdh = true then tags.Push("SDH")
    fmt = Str_Of(item.format)
    if fmt <> "" then tags.Push(fmt)
    if tags.Count() > 0 then parts.Push(tags.Join(" · "))
    return parts.Join("  ·  ")
end function
function Sub_NormalizeTrack(raw as object, defaultProvider as string, sourceType = "addon" as string) as dynamic
    if type(raw) <> "roAssociativeArray" then return invalid
    url = Str_Of(raw.url).Trim()
    if url = "" then url = Str_Of(raw.TrackName).Trim()
    if url = "" then return invalid
    rawLang = Str_Of(raw.lang)
    if rawLang = "" then rawLang = Str_Of(raw.language)
    if rawLang = "" then rawLang = Str_Of(raw.Language)
    if rawLang = "" then rawLang = Str_Of(raw.SubLanguageID)
    title = Str_Of(raw.title)
    if title = "" then title = Str_Of(raw.name)
    if title = "" then title = Str_Of(raw.release)
    if title = "" then title = Str_Of(raw.SubFileName)
    if title = "" then title = Str_Of(raw.DisplayTitle)
    if title = "" then title = Str_Of(raw.Description)
    prov = Str_Of(raw.provider)
    if prov = "" then prov = defaultProvider
    hintText = [title, Str_Of(raw.id), url].Join(" ")
    langKey = Lang_Variant(rawLang, title, url)
    langLabel = Lang_Name(langKey)
    forced = Bool_Of(raw.forced, false) or Bool_Of(raw.IsForced, false) or Sub_DetectForced(hintText)
    sdh = Bool_Of(raw.sdh, false) or Bool_Of(raw.hearingImpaired, false) or Bool_Of(raw.IsHearingImpaired, false) or Sub_DetectSdh(hintText)
    fmt = Sub_DetectFormat(Str_Of(raw.format) + Str_Of(raw.SubFormat), url)
    release = title.Trim()
    if LCase(release) = LCase(langLabel) or LCase(release) = LCase(rawLang) then release = ""
    if Len(release) > 48 then release = Left(release, 45).Trim() + "..."
    sid = Str_Of(raw.id)
    if sid = "" then sid = sourceType + "|" + prov + "|" + Sub_UrlKey(url)
    item = {
        id: sid
        url: url
        lang: rawLang
        langKey: langKey
        langLabel: langLabel
        provider: prov
        sourceType: sourceType
        forced: forced
        sdh: sdh
        format: fmt
        release: release
    }
    item.label = Sub_FormatLabel(item)
    return item
end function
sub Sub_MergeInto(target as object, incoming as object)
    if type(target) <> "roAssociativeArray" or type(incoming) <> "roAssociativeArray" then return
    tk = Str_Of(target.langKey)
    ik = Str_Of(incoming.langKey)
    if ik <> "" and ik <> "und"
        if tk = "" or tk = "und" or (tk = Lang_Base(tk) and ik <> Lang_Base(ik) and Lang_Base(ik) = tk)
            target.langKey = ik
            target.langLabel = incoming.langLabel
            if Str_Of(incoming.lang) <> "" then target.lang = incoming.lang
        end if
    end if
    target.forced = Bool_Of(target.forced, false) or Bool_Of(incoming.forced, false)
    target.sdh = Bool_Of(target.sdh, false) or Bool_Of(incoming.sdh, false)
    if Str_Of(target.format) = "" and Str_Of(incoming.format) <> "" then target.format = incoming.format
    if Str_Of(target.release) = "" and Str_Of(incoming.release) <> "" then target.release = incoming.release
    if Str_Of(target.provider) = "" and Str_Of(incoming.provider) <> "" then target.provider = incoming.provider
    target.label = Sub_FormatLabel(target)
end sub
function Fmt_Date(iso as string) as string
    parts = iso.Split("-")
    if parts.Count() < 3 then return iso
    months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    mIndex = parts[1].ToInt() - 1
    if mIndex < 0 or mIndex > 11 then return iso
    return parts[2].ToInt().ToStr() + " " + L(months[mIndex]) + " " + parts[0]
end function
function Screen_Hint(again as boolean) as string
    if not Screen_IsTv() then return L("Roku no deja que las apps acerquen o estiren el video. Usa el botón de formato o tamaño de imagen del control de tu tele.")
    if again then return L("Presiona * otra vez para abrir el menú de imagen de tu Roku TV. Ahí puedes cambiar el tamaño de la imagen, si tu tele lo permite.")
    return L("Roku no deja que las apps acerquen o estiren el video. Cierra este menú y presiona *: en el menú de imagen de tu Roku TV puedes cambiar el tamaño de la imagen, si tu tele lo permite.")
end function
