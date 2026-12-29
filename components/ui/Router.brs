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

sub Router_Mount(parent as object, node as object)
    if parent = invalid or node = invalid then return
    try
        if node.getParent() = invalid then parent.appendChild(node)
    catch e
    end try
end sub

sub Router_Detach(node as object)
    if node = invalid then return
    try
        node.callFunc("onUnmount")
    catch e
    end try
    try
        p = node.getParent()
        if p <> invalid then p.removeChild(node)
    catch e
    end try
end sub

sub Router_ChildrenClear(node as object)
    if node = invalid then return
    try
        if node.getChildCount() > 0 then node.removeChildrenIndex(node.getChildCount(), 0)
    catch e
    end try
end sub
