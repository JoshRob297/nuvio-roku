' Router.brs - navegacion y ciclo de vida de pantallas lazy de la shell.
' Funciones puras (testeables en brs-node) + helpers de montaje/desmontaje.

function Router_LazyNames() as object
    return ["ExpandedCard", "LiveScreen", "SettingsScreen", "MiniKeyboard", "ProfilePicker", "ProfilePin", "AuthScreen", "TrackAuth", "PartyJoin", "PartyPanel", "AmbientMode", "UpdatePrompt", "RatePanel", "TrailerPlayer", "PlayerScreen"]
end function

function Router_IsLazy(name as string) as boolean
    for each n in Router_LazyNames()
        if n = name then return true
    end for
    return false
end function

function Router_OverlayHost(name as string) as string
    if name = "LiveScreen" or name = "SettingsScreen" then return "screenHost"
    if name = "PlayerScreen" then return "playerHost"
    return "overlayHost"
end function

function Router_CanExpand(profile as string) as boolean
    return profile <> "low"
end function

function Router_StackPush(stack as object, entry as object) as boolean
    if type(stack) <> "roArray" or type(entry) <> "roAssociativeArray" then return false
    stack.Push(entry)
    return true
end function

function Router_StackPeek(stack as object) as dynamic
    if type(stack) <> "roArray" or stack.Count() = 0 then return invalid
    return stack[stack.Count() - 1]
end function

function Router_StackPop(stack as object) as dynamic
    if type(stack) <> "roArray" or stack.Count() = 0 then return invalid
    entry = stack[stack.Count() - 1]
    stack.Pop()
    return entry
end function

function Router_IsLowMemoryEvent(info as dynamic) as boolean
    if type(info) <> "roAssociativeArray" then return false
    if not info.DoesExist("generalMemoryLevel") then return false
    raw = info.generalMemoryLevel
    if raw = invalid or GetInterface(raw, "ifString") = invalid then return false
    lvl = LCase(raw.Trim())
    return lvl <> "" and lvl <> "normal"
end function

function Router_IsMounted(node as dynamic) as boolean
    if node = invalid then return false
    try
        return node.getParent() <> invalid
    catch e
        print "[router] isMounted err: "; e.message
        return false
    end try
end function

function Router_Mount(parent as dynamic, node as dynamic) as boolean
    if parent = invalid or node = invalid then return false
    try
        if node.getParent() = invalid
            ok = parent.appendChild(node)
            if not ok then print "[router] appendChild false parent="; parent.id; " node="; node.subtype()
            return ok
        end if
        return true
    catch e
        print "[router] mount err: "; e.message
        return false
    end try
end function

function Router_Create(parent as dynamic, kind as string) as dynamic
    node = invalid
    if parent <> invalid
        try
            node = parent.createChild(kind)
        catch e
            print "[router] createChild err "; kind; ": "; e.message
            node = invalid
        end try
    end if
    if node = invalid
        try
            node = CreateObject("roSGNode", kind)
        catch e
            print "[router] createObject err "; kind; ": "; e.message
            node = invalid
        end try
        if node <> invalid and parent <> invalid
            if not Router_Mount(parent, node) then print "[router] mount fallback failed: "; kind
        end if
    end if
    if node = invalid then print "[router] create failed: "; kind
    return node
end function

sub Router_Detach(node as dynamic)
    if node = invalid then return
    try
        node.callFunc("onUnmount")
    catch e
    end try
    try
        p = node.getParent()
        if p <> invalid then p.removeChild(node)
    catch e
        print "[router] detach err: "; e.message
    end try
end sub

sub Router_ChildrenClear(node as dynamic)
    if node = invalid then return
    try
        if node.getChildCount() > 0 then node.removeChildrenIndex(node.getChildCount(), 0)
    catch e
        print "[router] clear err: "; e.message
    end try
end sub
