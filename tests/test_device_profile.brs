' Suite unitaria de DeviceProfile y Router (sin SceneGraph).
sub main()
    ' ---- DeviceProfile: degradacion segura a low ----
    check("dp unknown -> low", DP_Classify({ gfx: "", ui: "", memLimitKb: 0, perfMode: "auto" }), "low")
    check("dp invalid -> low", DP_Classify(invalid), "low")
    check("dp directfb -> low", DP_Classify({ gfx: "directfb", ui: "fhd", memLimitKb: 200000, perfMode: "auto" }), "low")
    check("dp ui hd -> low", DP_Classify({ gfx: "opengl", ui: "hd", memLimitKb: 200000, perfMode: "auto" }), "low")
    check("dp low mem -> low", DP_Classify({ gfx: "opengl", ui: "fhd", memLimitKb: 60000, perfMode: "auto" }), "low")
    check("dp light mode -> low", DP_Classify({ gfx: "opengl", ui: "fhd", memLimitKb: 200000, perfMode: "light" }), "low")
    check("dp lite -> low", DP_Classify({ gfx: "opengl", ui: "fhd", memLimitKb: 200000, perfMode: "auto", lite: true }), "low")
    check("dp normal override -> mid", DP_Classify({ gfx: "directfb", ui: "fhd", memLimitKb: 200000, perfMode: "normal" }), "mid")
    check("dp gl mid mem -> mid", DP_Classify({ gfx: "opengl", ui: "fhd", memLimitKb: 100000, perfMode: "auto" }), "mid")
    check("dp gl high mem -> high", DP_Classify({ gfx: "opengl", ui: "fhd", memLimitKb: 200000, perfMode: "auto" }), "high")
    check("dp non-gl high mem -> mid", DP_Classify({ gfx: "unknown", ui: "fhd", memLimitKb: 200000, perfMode: "auto" }), "mid")
    check("dp summary contains profile", Instr(1, DP_Summary({ profile: "mid", gfx: "opengl", ui: "fhd", memLimitKb: 100000, perfMode: "auto" }), "profile=mid") > 0, true)

    ' ---- Router: registro lazy y pila pura ----
    check("router lazy livescreen", Router_IsLazy("LiveScreen"), true)
    check("router lazy settings", Router_IsLazy("SettingsScreen"), true)
    check("router lazy expanded", Router_IsLazy("ExpandedCard"), true)
    check("router lazy playerscreen true", Router_IsLazy("PlayerScreen"), true)
    check("router overlay host player", Router_OverlayHost("PlayerScreen"), "playerHost")
    check("router overlay host", Router_OverlayHost("SettingsScreen"), "screenHost")
    check("router overlay host default", Router_OverlayHost("AuthScreen"), "overlayHost")
    check("router no expand low", Router_CanExpand("low"), false)
    check("router expand mid", Router_CanExpand("mid"), true)
    check("router expand high", Router_CanExpand("high"), true)

    stack = []
    check("router push", Router_StackPush(stack, { id: "home" }), true)
    check("router push2", Router_StackPush(stack, { id: "details" }), true)
    check("router peek", Router_StackPeek(stack).id, "details")
    check("router pop", Router_StackPop(stack).id, "details")
    check("router pop2", Router_StackPop(stack).id, "home")
    check("router pop empty", Router_StackPop(stack), invalid)
    check("router peek empty", Router_StackPeek(stack), invalid)
    check("router push invalid", Router_StackPush(invalid, { id: "x" }), false)

    ' ---- Low memory event filter y guardas de montaje ----
    check("mem event invalid", Router_IsLowMemoryEvent(invalid), false)
    check("mem event empty AA", Router_IsLowMemoryEvent({}), false)
    check("mem event linkStatus only", Router_IsLowMemoryEvent({ linkStatus: true }), false)
    check("mem event normal", Router_IsLowMemoryEvent({ generalMemoryLevel: "normal" }), false)
    check("mem event NORMAL upper", Router_IsLowMemoryEvent({ generalMemoryLevel: "NORMAL" }), false)
    check("mem event low", Router_IsLowMemoryEvent({ generalMemoryLevel: "low" }), true)
    check("mem event critical", Router_IsLowMemoryEvent({ generalMemoryLevel: "critical" }), true)
    check("router isMounted invalid", Router_IsMounted(invalid), false)
    check("router mount invalid", Router_Mount(invalid, invalid), false)

    finish()
end sub
