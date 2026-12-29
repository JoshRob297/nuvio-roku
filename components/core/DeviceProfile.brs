' DeviceProfile.brs - perfil de hardware (low/mid/high) para arranque ligero.
' Requiere UtilPure.brs en el mismo scope XML (Str_Of/ToInt/Bool_Of/Perf_Mode/App_Lite).
' La deteccion es defensiva: cualquier API ausente o error cae a low.

function DP_EmptySpec() as object
    return { gfx: "", ui: "", memLimitKb: 0, memPct: -1, perfMode: "auto", lite: false, profile: "low" }
end function

' Clasificacion pura (testeable sin SceneGraph ni roDeviceInfo).
function DP_Classify(spec as object) as string
    if type(spec) <> "roAssociativeArray" then return "low"
    mode = LCase(Str_Of(spec.perfMode))
    if mode = "light" then return "low"
    if Bool_Of(spec.lite, false) then return "low"
    gfx = LCase(Str_Of(spec.gfx))
    ui = LCase(Str_Of(spec.ui))
    mem = ToInt(spec.memLimitKb, 0)
    detected = invalid
    glish = (gfx = "opengl" or gfx = "opengles" or gfx = "opengl es" or gfx = "opengl-es")
    if gfx = "directfb" then detected = "low"
    if ui = "sd" or ui = "hd" then detected = "low"
    if mem > 0 and mem < 92160 then detected = "low"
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

function DP_Detect() as object
    spec = DP_EmptySpec()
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
        end if
    catch e
    end try
    try
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            lim = mon.GetChannelMemoryLimit()
            if lim <> invalid then spec.memLimitKb = ToInt(lim, 0)
            pct = mon.GetMemoryLimitPercent()
            if pct <> invalid then spec.memPct = ToInt(pct, -1)
        end if
    catch e
    end try
    spec.profile = DP_Classify(spec)
    return spec
end function

function DP_Summary(spec as object) as string
    if type(spec) <> "roAssociativeArray" then return "profile=low"
    return "profile=" + Str_Of(spec.profile) + " gfx=" + Str_Of(spec.gfx) + " ui=" + Str_Of(spec.ui) + " memKb=" + ToInt(spec.memLimitKb, 0).ToStr() + " mode=" + Str_Of(spec.perfMode)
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
