' I18nService.brs - traduccion particionada por namespace de componente.
' source/main.brs construye m.global.i18n_<Componente> con solo las claves que ese componente
' usa (assets/i18n_partitions.json) y deja m.global.i18n completa solo para MainScene.
' I18n.brs cachea en m.i18n la particion de su propia VM: las pantallas y tareas secundarias
' ya no copian el diccionario completo (~77-117 KB) en cada instancia.

function I18n_ServiceField(name as string) as string
    if name = "" then return ""
    return "i18n_" + name
end function

function I18n_ServiceRead(globalNode as dynamic, field as string) as dynamic
    if globalNode = invalid or field = "" then return invalid
    if type(globalNode) = "roAssociativeArray"
        if globalNode.DoesExist(field) then return globalNode[field]
        return invalid
    end if
    try
        if globalNode.hasField(field) then return globalNode.getField(field)
    catch e
    end try
    return invalid
end function

function I18n_ServiceTableNamed(globalNode as dynamic, name as string) as object
    if name <> ""
        part = I18n_ServiceRead(globalNode, I18n_ServiceField(name))
        if type(part) = "roAssociativeArray" then return part
    end if
    full = I18n_ServiceRead(globalNode, "i18n")
    if type(full) = "roAssociativeArray" then return full
    return {}
end function

function I18n_ServiceTable(globalNode as dynamic, topNode as dynamic) as object
    name = ""
    if topNode <> invalid
        try
            rawName = topNode.subtype()
            if rawName <> invalid and GetInterface(rawName, "ifString") <> invalid then name = rawName
        catch e
        end try
    end if
    return I18n_ServiceTableNamed(globalNode, name)
end function

function I18n_Subset(full as object, keys as object) as object
    out = {}
    if type(full) <> "roAssociativeArray" or type(keys) <> "roArray" then return out
    for each k in keys
        if k <> invalid and GetInterface(k, "ifString") <> invalid
            if full.DoesExist(k) then out[k] = full[k]
        end if
    end for
    return out
end function
