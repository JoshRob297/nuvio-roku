' DeviceProfile.brs - perfil de hardware (low/mid/high) y presupuestos adaptativos.
' Requiere UtilPure.brs en el mismo scope XML (Str_Of/ToInt/Bool_Of/Perf_*).
' Fail-closed: cualquier API ausente, invalid o excepcion cae a low.

function DP_EmptySpec() as object
    return {
        model: "", modelName: "", modelType: "", os: "", osBuild: "", displayType: "", videoMode: ""
        gfx: "", ui: "", memLimitKb: 0, memAvailKb: 0, memPct: -1, memLevel: ""
        perfMode: "auto", lite: false, override: "auto", detected: "low", profile: "low"
        h264: false, hevc: false, av1: false, vp9: false, k4: false
        hdr10: false, dv: false
        ac3: false, eac3: false, dts: false, truehd: false, multi: false
    }
end function

function DP_BoolText(v as dynamic) as string
    if Bool_Of(v, false) then return "true"
    return "false"
end function

' Clasificacion pura (testeable sin SceneGraph ni roDeviceInfo).
function DP_Classify(spec as object) as string
    return Perf_ClassifySpec(spec)
end function

' Override manual: auto / low / mid / high (aliases: light/ligero, normal, alto).
function DP_OverrideNormalize(v as dynamic) as string
    return Perf_NormalizeOverride(v)
end function

function DP_ProfileWithOverride(detected as string, override as dynamic) as string
    ov = Perf_NormalizeOverride(override)
    if ov <> "auto" then return ov
    p = Perf_NormalizeProfile(detected)
    if p = "" then p = "low"
    return p
end function

function DP_Detect() as object
    spec = DP_EmptySpec()
    base = Perf_DetectBasic()
    if type(base) = "roAssociativeArray" then spec.Append(base)
    try
        di = CreateObject("roDeviceInfo")
        if di <> invalid
            spec.model = Str_Of(di.GetModel())
            spec.modelName = Str_Of(di.GetModelDisplayName())
            spec.modelType = Str_Of(di.GetModelType())
            spec.displayType = Str_Of(di.GetDisplayType())
            spec.videoMode = Str_Of(di.GetVideoMode())
            os = di.GetOSVersion()
            if type(os) = "roAssociativeArray"
                spec.os = Str_Of(os.major) + "." + Str_Of(os.minor) + "." + Str_Of(os.revision)
                spec.osBuild = Str_Of(os.build)
            end if
        end if
    catch e
    end try
    spec.h264 = Device_CanH264()
    spec.hevc = Device_CanHevc()
    spec.av1 = Device_CanAV1()
    spec.vp9 = Device_CanVP9()
    spec.k4 = spec.hevc and Left(LCase(spec.videoMode), 4) = "2160"
    spec.hdr10 = Device_CanHDR10()
    spec.dv = Device_CanDV()
    audio = Device_Audio()
    if type(audio) = "roAssociativeArray"
        spec.ac3 = Bool_Of(audio.ac3, false)
        spec.eac3 = Bool_Of(audio.eac3, false)
        spec.dts = Bool_Of(audio.dts, false)
        spec.truehd = Bool_Of(audio.truehd, false)
        spec.multi = Bool_Of(audio.multi, false)
    end if
    detectedSpec = {}
    detectedSpec.Append(spec)
    detectedSpec.override = "auto"
    spec.detected = Perf_ClassifySpec(detectedSpec)
    spec.override = Perf_ProfileOverride()
    spec.profile = DP_ProfileWithOverride(spec.detected, spec.override)
    m.dpSpec = spec
    return spec
end function

function DP_Snapshot() as object
    try
        if m.dpSpec <> invalid and type(m.dpSpec) = "roAssociativeArray" then return m.dpSpec
    catch e
    end try
    return DP_Detect()
end function

function DP_Summary(spec as object) as string
    if type(spec) <> "roAssociativeArray" then return "profile=low"
    return "profile=" + Str_Of(spec.profile) + " detected=" + Str_Of(spec.detected) + " override=" + Str_Of(spec.override) + " gfx=" + Str_Of(spec.gfx) + " ui=" + Str_Of(spec.ui) + " video=" + Str_Of(spec.videoMode) + " memKb=" + Perf_SafeInt(spec.memLimitKb, 0).ToStr() + " availKb=" + Perf_SafeInt(spec.memAvailKb, 0).ToStr() + " pct=" + Perf_SafeInt(spec.memPct, -1).ToStr() + " level=" + Str_Of(spec.memLevel) + " mode=" + Str_Of(spec.perfMode) + " hevc=" + DP_BoolText(spec.hevc) + " k4=" + DP_BoolText(spec.k4) + " hdr10=" + DP_BoolText(spec.hdr10) + " dv=" + DP_BoolText(spec.dv)
end function

' Aplica el perfil a m.global como escalar seguro y lo devuelve.
function DP_Apply(g as object) as string
    spec = DP_Detect()
    profile = Str_Of(spec.profile)
    if profile <> "low" and profile <> "mid" and profile <> "high" then profile = "low"
    if g <> invalid
        try
            if g.hasField("perfProfile")
                g.setField("perfProfile", profile)
            else
                g.addField("perfProfile", "string", false)
                g.setField("perfProfile", profile)
            end if
        catch e
        end try
    end if
    return profile
end function

function DP_Current(g as object) as string
    try
        if g <> invalid
            if type(g) = "roAssociativeArray" and g.profile <> invalid then return Str_Of(g.profile)
            if g.hasField("perfProfile") then
                p = Str_Of(g.perfProfile)
                if p = "low" or p = "mid" or p = "high" then return p
            end if
        end if
    catch e
    end try
    return "low"
end function

function DP_IsLow(g as object) as boolean
    return DP_Current(g) = "low"
end function

' Presupuestos por perfil. low conserva los topes seguros del build actual.
function DP_Budget(profile as dynamic) as object
    p = Perf_NormalizeProfile(profile)
    if p = "" then p = "low"
    if p = "high"
        return {
            profile: "high"
            metaCache: 160, logoCache: 500, posterMap: 450
            posterSlots: 4, posterPerRow: 16, posterBefore: 2, posterAfter: 6
            posterDiskFiles: 400, posterDiskAge: 14 * 86400
            gifFrames: 16, gifWindow: 4, gifMinFrames: 8
            prefetchMax: 5
            logoSize: "w500", backgroundSize: "w1280"
        }
    else if p = "mid"
        return {
            profile: "mid"
            metaCache: 120, logoCache: 400, posterMap: 300
            posterSlots: 3, posterPerRow: 12, posterBefore: 1, posterAfter: 4
            posterDiskFiles: 250, posterDiskAge: 10 * 86400
            gifFrames: 12, gifWindow: 3, gifMinFrames: 6
            prefetchMax: 4
            logoSize: "w500", backgroundSize: "w1280"
        }
    end if
    return {
        profile: "low"
        metaCache: 80, logoCache: 300, posterMap: 160
        posterSlots: 2, posterPerRow: 8, posterBefore: 0, posterAfter: 2
        posterDiskFiles: 120, posterDiskAge: 7 * 86400
        gifFrames: 8, gifWindow: 2, gifMinFrames: 4
        prefetchMax: 2
        logoSize: "w342", backgroundSize: "w780"
    }
end function

function DP_ImageSize(kind as string, profile as dynamic) as string
    b = DP_Budget(profile)
    k = LCase(Str_Of(kind))
    if k = "logo" then return Str_Of(b.logoSize)
    return Str_Of(b.backgroundSize)
end function

' Evaluacion pura de presion de memoria: evita vaciar caches cada 15 s en TVs
' de baja RAM cuando GetGeneralMemoryLevel() reporta "low" pero el canal aun
' tiene amplio margen (ej. 14% usado / 145 MB libres en JVC SI32RF).
function DP_MemTightSpec(memLevel as string, memPct as integer, memAvailKb as integer) as boolean
    lvl = LCase(Str_Of(memLevel).Trim())
    if lvl = "critical" then return true
    if memPct >= 88 then return true
    if memAvailKb > 0 and memAvailKb < 16384 then return true
    if lvl = "low"
        if memPct < 0 and memAvailKb <= 0 then return true
        if memPct >= 70 then return true
        if memAvailKb > 0 and memAvailKb < 32768 then return true
    end if
    return false
end function

' Umbral proactivo de memoria: devuelve true si conviene recortar caches/prefetch
' antes de recibir un LowGeneralMemory o un warning de roAppMemoryMonitor.
function DP_MemTightLive() as boolean
    lvl = ""
    pct = -1
    avail = 0
    try
        di = CreateObject("roDeviceInfo")
        if di <> invalid then lvl = LCase(Str_Of(di.GetGeneralMemoryLevel()))
    catch e
    end try
    try
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            pct = Perf_SafeInt(mon.GetMemoryLimitPercent(), -1)
            avail = Perf_SafeInt(mon.GetChannelAvailableMemory(), 0)
        end if
    catch e
    end try
    return DP_MemTightSpec(lvl, pct, avail)
end function
