sub showPage(name as string)
    Gif_Hide()
    if name <> "home" then Poster_Stop()
    hideExpanded()
    m.page = name
    if name = "folder" then m.nav.active = "home" else m.nav.active = name
    m.homePage.visible = name = "home"
    m.searchPage.visible = name = "search"
    m.discoverPage.visible = name = "discover"
    m.libraryPage.visible = name = "library" or name = "folder"
    Live_ShowPage(name = "live")
    m.hero.visible = false
    if name <> "folder" and Bool_Of(m.libraryGrid, false)
        m.libraryGrid = false
        Grid_Layout()
    end if
    if name = "home"
        if m.needsReload or not m.homeLoaded
            loadHome()
            return
        end if
        refreshContinueRow()
        if m.homeRows.visible
            m.hero.visible = true
            showHeroFor(getRowItem(m.homeRows, m.homeRows.rowItemFocused))
        end if
    else if name = "library"
        buildLibrary()
    else if name = "folder"
        m.libraryRows.visible = true
        m.libraryEmpty.visible = false
        m.hero.visible = true
        showHeroFor(getRowItem(m.libraryRows, [0, 0]))
    else if name = "search"
        m.searchFocus = "keyboard"
        Recent_Refresh()
    else if name = "discover"
        m.discFocus = "bar"
        Disc_Show()
    end if
    if m.area = "page" and not overlayOpen() then focusPage()
end sub

sub Focus_Scene()
    node = m.top.focusedChild
    deepest = invalid
    guard = 0
    while node <> invalid and guard < 30
        deepest = node
        if node.isSameNode(m.top) then exit while
        inner = node.focusedChild
        if inner = invalid or inner.isSameNode(node) then exit while
        node = inner
        guard = guard + 1
    end while
    if deepest <> invalid and not deepest.isSameNode(m.top) then deepest.setFocus(false)
    m.top.setFocus(true)
end sub

sub focusPage()
    if m.top.dialog <> invalid then return
    if m.page = "home"
        if m.homeRows.visible and m.homeRows.content <> invalid and m.homeRows.content.getChildCount() > 0
            m.homeRows.setFocus(true)
        else
            Focus_Scene()
        end if
    else if m.page = "discover"
        Disc_Focus()
    else if m.page = "search"
        if m.searchFocus = "results" and searchHasResults()
            m.searchRows.setFocus(true)
        else if m.searchFocus = "recent" and m.recent.visible
            m.recent.setFocus(true)
        else if m.searchFocus = "button" and m.discoverButton.visible
            m.discoverButton.setFocus(true)
            Disc_ButtonPaint(true)
        else
            m.searchFocus = "keyboard"
            m.keyboard.setFocus(true)
        end if
    else if m.page = "live" and m.livePage <> invalid
        m.livePage.setFocus(true)
    else if m.page = "library" or m.page = "folder"
        if m.libraryRows.visible
            m.libraryRows.setFocus(true)
        else
            Focus_Scene()
        end if
    end if
end sub

sub applyRowSizes(rows as object)
    root = rows.content
    sizes = []
    heights = []
    labels = []
    names = Bool_Of(St_Pref("posterLabels"), false)
    if root <> invalid
        cwLandscape = St_Pref("cwStyle") <> "poster"
        for i = 0 to root.getChildCount() - 1
            row = root.getChild(i)
            shape = "poster"
            if row.hasField("shape") then shape = row.shape
            if Cw_IsRow(row) and cwLandscape then shape = "card"
            more = row.hasField("gridPart") and row.gridPart > 0
            extra = 0
            named = names and not Cw_IsRow(row) and shape <> "hero"
            if named then extra = 44
            if not row.hasField("labels")
                row.addFields({ labels: named })
            else if row.labels <> named
                row.labels = named
            end if
            labels.Push(not more and shape <> "hero")
            if shape = "hero"
                sizes.Push([1600, 500])
                heights.Push(560)
            else if shape = "card"
                sizes.Push([400, 225])
                if more then heights.Push(249) else heights.Push(305)
            else if shape = "landscape"
                sizes.Push([356, 200])
                if more then heights.Push(224 + extra) else heights.Push(280 + extra)
            else if shape = "square"
                sizes.Push([240, 240])
                if more then heights.Push(264 + extra) else heights.Push(320 + extra)
            else
                sizes.Push([200, 300])
                if more then heights.Push(324 + extra) else heights.Push(380 + extra)
            end if
        end for
    end if
    if sizes.Count() = 0
        sizes.Push([200, 300])
        heights.Push(380)
        labels.Push(true)
    end if
    rows.rowItemSize = sizes
    rows.rowHeights = heights
    rows.showRowLabel = labels
end sub

function Home_Mode() as string
    mode = Str_Of(St_Pref("homeLayout"))
    if mode = "grid" or mode = "classic" then return mode
    return "modern"
end function

function Home_Grid() as boolean
    return Home_Mode() = "grid"
end function

sub Grid_Layout()
    if m.homeRows = invalid or m.hero = invalid or m.libraryRows = invalid then return
    mode = Home_Mode()
    if mode = "modern"
        m.homeRows.translation = [152, 560]
        m.homeRows.numRows = 2
        m.homeRows.rowFocusAnimationStyle = "fixedFocus"
    else
        m.homeRows.translation = [152, 150]
        m.homeRows.numRows = 4
        if mode = "grid" then m.homeRows.rowFocusAnimationStyle = "floatingFocus" else m.homeRows.rowFocusAnimationStyle = "fixedFocus"
    end if
    m.homeRows.vertFocusAnimationStyle = "fixedFocus"
    m.hero.wide = mode <> "modern" or Bool_Of(St_Pref("heroFull"), false)
    if Bool_Of(m.libraryGrid, false) then style = "floatingFocus" else style = "fixedFocus"
    m.libraryRows.rowFocusAnimationStyle = style
    Home_CarouselTimer()
end sub

function Home_Decorate(content as object) as object
    if content = invalid then return content
    mode = Home_Mode()
    if mode = "modern" then return content
    hero = invalid
    if Bool_Of(St_Pref("heroSection"), true) then hero = Hero_Row(content)
    if mode = "grid" then content = Grid_Wrap(content, true)
    if hero <> invalid then content.insertChild(hero, 0)
    return content
end function

function Hero_Row(content as object) as dynamic
    chosen = St_Pref("heroCatalogs")
    wanted = {}
    if type(chosen) = "roArray"
        for each k in chosen
            if IsStr(k) and k <> "" then wanted[k] = true
        end for
    end if
    picked = []
    fallback = []
    for i = 0 to content.getChildCount() - 1
        row = content.getChild(i)
        if not Cw_IsRow(row) and row.hasField("key") and row.getChildCount() > 0
            first = row.getChild(0)
            if first.itemType <> "folder"
                if wanted.DoesExist(Hero_Key(row.key)) then picked.Push(row)
                if fallback.Count() < 3 then fallback.Push(row)
            end if
        end if
    end for
    if picked.Count() = 0
        if wanted.Count() > 0 then return invalid
        picked = fallback
    end if
    hero = CreateObject("roSGNode", "ContentNode")
    hero.id = "herocar"
    hero.addFields({ key: "herocar", shape: "hero" })
    seen = {}
    for n = 0 to 19
        for each row in picked
            if n < row.getChildCount() and hero.getChildCount() < 10
                item = row.getChild(n)
                id = Str_Of(item.metaId)
                art = Str_Of(item.background) <> "" or Left(id, 2) = "tt"
                if art and not seen.DoesExist(id)
                    seen[id] = true
                    copy = Grid_Copy(item)
                    copy.addFields({ heroCard: true })
                    hero.appendChild(copy)
                end if
            end if
        end for
    end for
    if hero.getChildCount() = 0 then return invalid
    return hero
end function

function Hero_Key(key as string) as string
    return key.Replace("|", "_")
end function

function Home_FocusRow() as dynamic
    if m.homeRows = invalid or m.homeRows.content = invalid then return invalid
    focus = m.homeRows.rowItemFocused
    if type(focus) <> "roArray" or focus.Count() < 1 then return invalid
    return m.homeRows.content.getChild(focus[0])
end function

sub Home_HeroState()
    if m.page <> "home"
        m.hero.bare = false
        m.hero.dots = { count: 0, index: 0 }
        return
    end if
    if not m.hero.visible and not Bool_Of(m.heroHidden, false) then return
    mode = Home_Mode()
    bare = false
    show = true
    dots = { count: 0, index: 0 }
    if mode <> "modern"
        row = Home_FocusRow()
        if row <> invalid and row.id = "herocar"
            focus = m.homeRows.rowItemFocused
            dots = { count: row.getChildCount(), index: focus[1] }
        else if mode = "classic" and Bool_Of(St_Pref("classicGradient"), false)
            bare = true
        else
            show = false
        end if
    end if
    m.hero.bare = bare
    m.hero.dots = dots
    m.heroHidden = not show
    m.hero.visible = show
end sub

sub Home_CarouselTimer()
    if m.carouselTimer = invalid
        m.carouselTimer = m.top.createChild("Timer")
        m.carouselTimer.repeat = true
        m.carouselTimer.duration = 10
        m.carouselTimer.observeField("fire", "onCarouselTimer")
    end if
    m.carouselTimer.control = "stop"
    m.carouselWait = 1
    if Home_Mode() <> "modern" and Bool_Of(St_Pref("heroSection"), true) then m.carouselTimer.control = "start"
end sub

sub onCarouselTimer()
    m.lastAct = "onCarouselTimer"
    if m.page <> "home" or m.area <> "page" or overlayOpen() or m.busy or not m.homeRows.isInFocusChain()
        m.carouselWait = 1
        return
    end if
    row = Home_FocusRow()
    if row = invalid or row.id <> "herocar" or row.getChildCount() < 2
        m.carouselWait = 1
        return
    end if
    if m.carouselWait > 0
        m.carouselWait = m.carouselWait - 1
        return
    end if
    focus = m.homeRows.rowItemFocused
    nxt = focus[1] + 1
    if nxt >= row.getChildCount() then nxt = 0
    m.homeRows.jumpToRowItem = [focus[0], nxt]
end sub

function Grid_Cols(shape as string) as integer
    if shape = "landscape" or shape = "card" then return 4
    if shape = "square" then return 6
    return 7
end function

function Grid_Wrap(content as object, cap as boolean) as object
    if content = invalid then return content
    if m.gridFull = invalid or cap then m.gridFull = {}
    root = CreateObject("roSGNode", "ContentNode")
    rows = []
    for i = 0 to content.getChildCount() - 1
        rows.Push(content.getChild(i))
    end for
    for each row in rows
        if Cw_IsRow(row) or row.id = "herocar" or row.getChildCount() = 0
            root.appendChild(row)
        else
            Grid_Split(root, row, cap)
        end if
    end for
    return root
end function

sub Grid_Split(root as object, row as object, cap as boolean)
    items = []
    for i = 0 to row.getChildCount() - 1
        items.Push(row.getChild(i))
    end for
    shape = "poster"
    if row.hasField("shape") then shape = Str_Of(row.shape)
    cols = Grid_Cols(shape)
    key = Home_RowKey(row)
    shown = items.Count()
    more = cap and shown > cols * 3
    if more
        shown = cols * 3 - 1
        m.gridFull[key] = { title: Str_Of(row.title), items: items }
    end if
    row.removeChildrenIndex(row.getChildCount(), 0)
    if not row.hasField("gridPart") then row.addFields({ gridPart: 0 })
    part = 0
    chunk = row
    for i = 0 to shown - 1
        if i > 0 and i mod cols = 0
            root.appendChild(chunk)
            part = part + 1
            chunk = Grid_Chunk(row, key, part)
        end if
        chunk.appendChild(items[i])
    end for
    if more
        if chunk.getChildCount() >= cols
            root.appendChild(chunk)
            part = part + 1
            chunk = Grid_Chunk(row, key, part)
        end if
        tile = CreateObject("roSGNode", "ContentNode")
        tile.title = L("Ver todo")
        tile.addFields({ itemType: "seeall", gridKey: key, metaId: "", idx: shown })
        chunk.appendChild(tile)
    end if
    root.appendChild(chunk)
end sub

function Grid_Chunk(row as object, key as string, part as integer) as object
    chunk = CreateObject("roSGNode", "ContentNode")
    chunk.id = row.id
    extra = { key: key + "#" + part.ToStr(), gridPart: part }
    for each name in ["shape", "pinned"]
        if row.hasField(name) then extra[name] = row.getField(name)
    end for
    chunk.addFields(extra)
    return chunk
end function

function Item_Fields() as object
    return ["itemType", "metaId", "videoId", "background", "metaLine", "episodeLabel", "progress", "altIds", "logo", "rating", "fallback", "idx", "badge", "kicker", "subtitle", "watched", "portrait", "remote", "gif", "heroVideo", "colTitle", "hideTitle", "folder", "released", "cwSeason", "cwEpisode", "cwNext", "cwAt"]
end function

function Grid_Copy(src as object) as object
    node = CreateObject("roSGNode", "ContentNode")
    node.title = src.title
    node.HDPosterUrl = src.HDPosterUrl
    node.description = src.description
    extra = {}
    for each name in Item_Fields()
        if src.hasField(name)
            value = src.getField(name)
            if value <> invalid then extra[name] = value
        end if
    end for
    node.addFields(extra)
    return node
end function

sub Grid_SeeAll(tile as object)
    key = Str_Of(tile.gridKey)
    if Left(key, 5) = "iptv:"
        Disc_OpenKey(key)
        return
    end if
    found = Srv_FromKey(key)
    if found <> invalid
        title = Str_Of(found.lib.name) + "  ·  " + Str_Of(found.sv.name)
        m.folderGrid = true
        Folder_Load(title, { title: title, grid: true, sources: [{ provider: "server", sv: Str_Of(found.sv.id), lib: Str_Of(found.lib.id), title: title }] })
        return
    end if
    title = ""
    if m.gridFull <> invalid and m.gridFull.DoesExist(key) then title = m.gridFull[key].title
    if type(m.catalogs) = "roArray"
        for each c in m.catalogs
            if type(c) = "roAssociativeArray" and Str_Of(c.key) = key
                if title = "" then title = Str_Of(c.name)
                source = { provider: "addon", base: Str_Of(c.base), type: Str_Of(c.kind), catalogId: Str_Of(c.id), title: title }
                m.folderGrid = true
                Folder_Load(title, { title: title, grid: true, sources: [source] })
                return
            end if
        end for
    end if
    if m.gridFull = invalid or not m.gridFull.DoesExist(key) then return
    info = m.gridFull[key]
    row = CreateObject("roSGNode", "ContentNode")
    row.title = info.title
    shape = "poster"
    parent = tile.getParent()
    if parent <> invalid and parent.hasField("shape") then shape = Str_Of(parent.shape)
    row.addFields({ shape: shape, key: "all:" + key })
    for i = 0 to info.items.Count() - 1
        copy = Grid_Copy(info.items[i])
        if copy.hasField("idx") then copy.idx = i
        row.appendChild(copy)
    end for
    source = CreateObject("roSGNode", "ContentNode")
    source.appendChild(row)
    hideExpanded()
    m.folderTitle = info.title
    m.libraryRows.content = invalid
    m.libraryGrid = true
    Grid_Layout()
    m.libraryRows.content = Grid_Wrap(source, false)
    applyRowSizes(m.libraryRows)
    m.area = "page"
    showPage("folder")
end sub

sub refreshContinueRow()
    pt = CreateObject("roTimespan")
    m.lastAct = "refreshContinueRow"
    refreshContinueRow_Run()
    Perf_Log("refreshContinueRow", pt)
end sub

sub refreshContinueRow_Run()
    root = m.homeRows.content
    if root = invalid then return
    prefs = St_Prefs()
    list = St_ProgressView()
    sig = Cw_Signature(list, prefs)
    at = 0
    first = root.getChild(0)
    if first <> invalid and first.id = "herocar" then at = 1
    oldCount = 0
    while root.getChildCount() > at + oldCount and Cw_IsRow(root.getChild(at + oldCount))
        oldCount = oldCount + 1
    end while
    if sig = Str_Of(m.cwSig) and oldCount = ToInt(m.cwRowCount, -1) then return
    rows = Content_ContinueRows(list, prefs)
    style = Str_Of(prefs.cwStyle)
    sameCount = rows.Count() = oldCount
    if sameCount and oldCount > 0 and style = Str_Of(m.cwBuiltStyle)
        for i = 0 to rows.Count() - 1
            root.replaceChild(rows[i], at + i)
        end for
    else
        while root.getChildCount() > at and Cw_IsRow(root.getChild(at))
            root.removeChildIndex(at)
        end while
        for i = rows.Count() - 1 to 0 step -1
            root.insertChild(rows[i], at)
        end for
        applyRowSizes(m.homeRows)
    end if
    m.cwSig = sig
    m.cwBuiltStyle = style
    m.cwRowCount = rows.Count()
    if root.getChildCount() > 0 and not m.emptyState.visible then m.homeRows.visible = true
end sub

function Cw_IsRow(row as dynamic) as boolean
    if row = invalid then return false
    return row.id = "cw" or row.id = "cwup"
end function

sub Srv_LibraryTiles(root as object)
    row = invalid
    for each sv in Srv_List()
        if sv.on <> false and type(sv.libs) = "roArray"
            for each lib in sv.libs
                if lib.on <> false
                    if row = invalid
                        row = root.createChild("ContentNode")
                        row.title = L("Tus servidores")
                    end if
                    Content_Item(row, { title: Str_Of(lib.name) + "  ·  " + Str_Of(sv.name), kind: "seeall", metaId: "", poster: "", metaLine: TypePlural(Str_Of(lib.kind)), gridKey: Srv_GridKey(sv, lib) })
                end if
            end for
        end if
    end for
end sub

function Library_ByKind(items as object) as object
    order = ["movie", "series"]
    groups = {}
    for each e in items
        if type(e) = "roAssociativeArray"
            k = LCase(Str_Of(e.kind))
            if k = "" then k = "other"
            if not groups.DoesExist(k)
                groups[k] = []
                known = false
                for each o in order
                    if o = k then known = true
                end for
                if not known then order.Push(k)
            end if
            groups[k].Push(e)
        end if
    end for
    rows = []
    for each k in order
        if groups.DoesExist(k)
            title = TypePlural(k)
            if k = "other" then title = L("Otros")
            rows.Push({ title: title, items: groups[k] })
        end if
    end for
    return rows
end function

sub buildLibrary()
    m.libraryGrid = false
    Grid_Layout()
    root = CreateObject("roSGNode", "ContentNode")
    rows = invalid
    source = Track_LibSource(St_Integrations())
    if source <> ""
        cache = St_ReadFile("tlib_" + St_ActiveProfile().id)
        if type(cache) = "roAssociativeArray" and Str_Of(cache.source) = source and type(cache.rows) = "roArray" then rows = cache.rows
    end if
    if rows = invalid then rows = Library_ByKind(St_Library())
    pattern = Poster_Pattern("library")
    for each r in rows
        if type(r) = "roAssociativeArray" and type(r.items) = "roArray" and r.items.Count() > 0
            row = root.createChild("ContentNode")
            row.title = Str_Of(r.title)
            for each e in r.items
                if type(e) = "roAssociativeArray"
                    poster = Str_Of(e.poster)
                    fallback = ""
                    if pattern <> ""
                        custom = Poster_Custom(pattern, Str_Of(e.id), "", Str_Of(e.kind))
                        if custom <> ""
                            fallback = poster
                            poster = custom
                        end if
                    end if
                    Content_Item(row, {
                        fallback: fallback
                        title: Str_Of(e.name)
                        poster: poster
                        description: ""
                        kind: Str_Of(e.kind)
                        metaId: Str_Of(e.id)
                        videoId: ""
                        background: ""
                        metaLine: TypeLabel(Str_Of(e.kind))
                        episodeLabel: ""
                        progress: 0.0
                    })
                end if
            end for
        end if
    end for
    Srv_LibraryTiles(root)
    Cloud_LibraryRow(root)
    prev = m.libraryRows.rowItemFocused
    m.libraryRows.content = root
    applyRowSizes(m.libraryRows)
    if root.getChildCount() > 0
        col = 0
        rowAt = 0
        if type(prev) = "roArray" and prev.Count() > 1
            rowAt = prev[0]
            col = prev[1]
        end if
        if rowAt < 0 or rowAt >= root.getChildCount() then rowAt = 0
        last = root.getChild(rowAt).getChildCount() - 1
        if col > last then col = last
        if col < 0 then col = 0
        m.libraryRows.jumpToRowItem = [rowAt, col]
    end if
    hasItems = root.getChildCount() > 0
    m.libraryRows.visible = hasItems
    m.libraryEmpty.text = L("Tu biblioteca está vacía. Abre cualquier título y elige Mi lista para guardarlo aquí.")
    m.libraryEmpty.visible = not hasItems
    m.hero.visible = hasItems
    if hasItems then showHeroFor(getRowItem(m.libraryRows, m.libraryRows.jumpToRowItem))
end sub

function searchHasResults() as boolean
    root = m.searchRows.content
    return root <> invalid and root.getChildCount() > 0
end function

function searchKey(key as string) as boolean
    inResults = m.searchRows.isInFocusChain()
    if m.searchFocus = "button" and m.discoverButton.hasFocus()
        if key = "up" or key = "back"
            Search_ToKeyboard()
            return true
        end if
        if key = "OK"
            Disc_ButtonPaint(false)
            m.area = "page"
            showPage("discover")
            return true
        end if
        if key = "right"
            Search_ToRight()
            return true
        end if
        if key = "left"
            Disc_ButtonPaint(false)
            focusNav()
            return true
        end if
        return true
    end if
    if key = "back"
        focusNav()
        return true
    end if
    if inResults
        if key = "left"
            Search_ToKeyboard()
            return true
        end if
        return false
    end if
    if key = "right"
        Search_ToRight()
        return true
    end if
    if key = "down" and m.discoverButton.visible and m.keyboard.isInFocusChain()
        m.searchFocus = "button"
        m.discoverButton.setFocus(true)
        Disc_ButtonPaint(true)
        return true
    end if
    if key = "left"
        focusNav()
        return true
    end if
    return false
end function

sub Search_ToKeyboard()
    Disc_ButtonPaint(false)
    m.searchFocus = "keyboard"
    m.keyboard.setFocus(true)
end sub

sub Search_ToRight()
    if searchHasResults() and m.searchRows.visible
        Disc_ButtonPaint(false)
        m.searchFocus = "results"
        m.searchRows.setFocus(true)
        if Str_Of(m.lastQuery) <> "" then St_AddSearch(m.lastQuery)
    else if m.recent.visible
        Disc_ButtonPaint(false)
        m.searchFocus = "recent"
        m.recent.setFocus(true)
    end if
end sub

sub onSearchText()
    m.lastAct = "onSearchText"
    Ambient_Poke()
    m.searchText.text = m.keyboard.text
    m.searchTimer.control = "stop"
    if m.keyboard.text.Trim() = ""
        if m.searchTask <> invalid
            m.searchTask.unobserveField("row")
            m.searchTask.unobserveField("done")
            m.searchTask.control = "STOP"
            m.searchTask = invalid
        end if
        m.lastQuery = ""
        m.searchRows.content = CreateObject("roSGNode", "ContentNode")
        m.searchRows.visible = false
        Recent_Refresh()
        Search_Idle()
        return
    end if
    m.recent.visible = false
    m.searchTimer.control = "start"
end sub

sub onSearchTimer()
    m.lastAct = "onSearchTimer"
    query = m.keyboard.text.Trim()
    if Len(query) >= 2 and query <> m.lastQuery then runSearch(query)
end sub

sub runSearch(query as string)
    text = query.Trim()
    if text = "" then return
    m.lastQuery = text
    m.searchText.text = text
    if m.keyboard.isInFocusChain() then m.searchFocus = "keyboard"
    if m.manifests.Count() = 0 and m.livePage = invalid
        m.searchStatus.text = L("Primero agrega addons.")
        m.searchStatus.visible = true
        return
    end if
    if m.searchTask <> invalid
        m.searchTask.unobserveField("row")
        m.searchTask.unobserveField("done")
        m.searchTask.control = "STOP"
    end if
    m.recent.visible = false
    m.searchRoot = CreateObject("roSGNode", "ContentNode")
    m.searchRows.content = m.searchRoot
    m.searchRows.visible = false
    m.searchStatus.text = L("Buscando ") + Chr(34) + text + Chr(34) + "..."
    m.searchStatus.visible = true
    m.searchTask = CreateObject("roSGNode", "SearchTask")
    m.searchTask.manifests = m.manifests
    m.searchTask.query = text
    m.searchTask.limit = m.prefs.rowSize
    m.searchTask.observeField("row", "onSearchRow")
    m.searchTask.observeField("done", "onSearchDone")
    m.searchTask.control = "RUN"
end sub

sub onSearchRow(event as object)
    m.lastAct = "onSearchRow"
    task = event.getRoSGNode()
    if m.searchTask = invalid or not task.isSameNode(m.searchTask) then return
    data = task.row
    if type(data) <> "roAssociativeArray" or type(data.items) <> "roArray" then return
    row = CreateObject("roSGNode", "ContentNode")
    row.title = Str_Of(data.title)
    for each it in data.items
        Content_Item(row, it)
    end for
    if row.getChildCount() = 0 then return
    m.searchRoot.appendChild(row)
    if not m.searchRows.visible
        m.searchRows.content = m.searchRoot
        m.searchRows.visible = true
        m.searchStatus.visible = false
        if m.searchFocus = "results" and m.page = "search" and m.area = "page" and not overlayOpen() then m.searchRows.setFocus(true)
    end if
end sub

sub onSearchDone(event as object)
    m.lastAct = "onSearchDone"
    task = event.getRoSGNode()
    if m.searchTask = invalid or not task.isSameNode(m.searchTask) then return
    m.searchTask = invalid
    if task.searchable = 0
        m.searchStatus.text = L("Ninguno de tus addons tiene búsqueda. Agrega uno que la tenga, como Cinemeta o TMDB.")
        m.searchStatus.visible = true
    else if m.searchRoot.getChildCount() = 0
        m.searchStatus.text = L("Sin resultados para ") + Chr(34) + m.lastQuery + Chr(34) + "."
        m.searchStatus.visible = true
    end if
end sub


' ---- Migrado desde components/Discover.brs (Fase 3B: consolidacion de scope MainScene) ----
sub Disc_Setup()
    m.discoverPage = m.top.findNode("discoverPage")
    m.discoverBar = m.top.findNode("discoverBar")
    m.discoverRows = m.top.findNode("discoverRows")
    m.discoverStatus = m.top.findNode("discoverStatus")
    m.discoverButton = m.top.findNode("discoverButton")
    m.discoverButtonBg = m.top.findNode("discoverButtonBg")
    m.discoverButtonText = m.top.findNode("discoverButtonText")
    m.discoverButtonIcon = m.top.findNode("discoverButtonIcon")
    m.recent = m.top.findNode("recentSearches")
    m.discoverButtonText.font.size = 28
    m.discoverButtonText.text = L("Descubrir")
    m.top.findNode("discoverHeading").text = L("Descubrir")
    m.discoverRows.observeField("rowItemSelected", "onRowSelected")
    m.discoverRows.observeField("rowItemFocused", "onDiscoverFocused")
    m.discoverBar.observeField("event", "onDiscoverBar")
    m.recent.observeField("event", "onRecentEvent")
    m.disc = { ready: false, cats: [], kind: "", catKey: "", genre: "", items: [], skip: 0, more: false, loading: false, sig: "" }
    Disc_Location()
end sub

function Disc_Where() as string
    loc = Str_Of(St_Pref("discoverLocation"))
    if loc <> "sidebar" and loc <> "off" then loc = "search"
    return loc
end function

sub Disc_Location()
    loc = Disc_Where()
    m.nav.discover = loc = "sidebar"
    m.discoverButton.visible = loc = "search"
    Disc_ButtonPaint(false)
end sub

sub Disc_ButtonPaint(on as boolean)
    if on
        m.discoverButtonBg.blendColor = "0xFFFFFFFF"
        m.discoverButtonText.color = "0x0C0C0FFF"
        m.discoverButtonIcon.blendColor = "0x0C0C0FFF"
    else
        m.discoverButtonBg.blendColor = "0x1C1C22FF"
        m.discoverButtonText.color = "0xF2F2F7FF"
        m.discoverButtonIcon.blendColor = "0xD8D8E0FF"
    end if
end sub

sub Disc_Show()
    cats = []
    if type(m.catalogs) = "roArray"
        for each c in m.catalogs
            if type(c) = "roAssociativeArray" and Str_Of(c.base) <> "" and Str_Of(c.id) <> "" then cats.Push(c)
        end for
    end if
    keys = []
    for each c in cats
        keys.Push(Str_Of(c.key))
    end for
    sig = keys.Join("|")
    if m.disc.ready and sig = m.disc.sig
        Disc_Chips()
        return
    end if
    m.disc.sig = sig
    m.disc.cats = cats
    m.disc.ready = true
    if cats.Count() = 0
        m.discoverBar.chips = []
        m.discoverRows.content = invalid
        m.discoverRows.visible = false
        m.discoverStatus.text = L("No hay catálogos cargados. Primero agrega un addon con catálogos.")
        m.discoverStatus.visible = true
        return
    end if
    saved = Str_Of(St_Get("discoverCat_" + St_ActiveProfile().id, ""))
    pick = cats[0]
    for each c in cats
        if c.key = saved then pick = c
    end for
    m.disc.kind = Str_Of(pick.kind)
    m.disc.catKey = pick.key
    m.disc.genre = ""
    Disc_Chips()
    Disc_Load(true)
end sub

sub Disc_OpenKey(key as string)
    St_Set("discoverCat_" + St_ActiveProfile().id, key)
    m.disc.ready = false
    m.disc.sig = ""
    m.area = "page"
    showPage("discover")
end sub

function Disc_Catalog() as dynamic
    for each c in m.disc.cats
        if c.key = m.disc.catKey then return c
    end for
    return invalid
end function

function Disc_Kinds() as object
    out = []
    seen = {}
    for each c in m.disc.cats
        k = Str_Of(c.kind)
        if not seen.DoesExist(k)
            seen[k] = true
            out.Push(k)
        end if
    end for
    return out
end function

sub Disc_Chips()
    cat = Disc_Catalog()
    if cat = invalid then return
    chips = [{ id: "type", label: L("Tipo"), value: TypePlural(m.disc.kind) }]
    chips.Push({ id: "catalog", label: L("Catálogo"), value: Str_Glyphs(Str_Of(cat.name)) })
    if type(cat.genres) = "roArray" and cat.genres.Count() > 0
        if Bool_Of(cat.needsExtra, false) and m.disc.genre = "" then m.disc.genre = cat.genres[0]
        g = m.disc.genre
        if g = "" then g = L("Predeterminado")
        chips.Push({ id: "genre", label: Disc_FilterLabel(cat), value: Str_Glyphs(g) })
    end if
    m.discoverBar.chips = chips
end sub

sub Disc_Load(reset as boolean)
    cat = Disc_Catalog()
    if cat = invalid then return
    if reset
        m.disc.items = []
        m.disc.skip = 0
        m.disc.more = true
        m.discoverRows.content = CreateObject("roSGNode", "ContentNode")
        m.discoverRows.visible = false
        m.discoverStatus.text = L("Cargando...")
        m.discoverStatus.visible = true
    end if
    if m.discTask <> invalid then m.discTask.unobserveField("result")
    task = CreateObject("roSGNode", "DiscoverTask")
    task.base = cat.base
    task.kind = cat.kind
    task.catalogId = cat.id
    if Bool_Of(cat.needsExtra, false) and m.disc.genre = "" and type(cat.genres) = "roArray" and cat.genres.Count() > 0 then m.disc.genre = cat.genres[0]
    task.genre = m.disc.genre
    task.filter = Str_Of(cat.filter)
    task.skip = m.disc.skip
    task.observeField("result", "onDiscoverResult")
    task.control = "RUN"
    m.discTask = task
    m.disc.loading = true
end sub

sub onDiscoverResult(event as object)
    m.lastAct = "onDiscoverResult"
    task = event.getRoSGNode()
    if m.discTask = invalid or not task.isSameNode(m.discTask) then return
    m.discTask = invalid
    m.disc.loading = false
    r = task.result
    if type(r) <> "roAssociativeArray" then r = { items: [], count: 0, error: "" }
    seen = {}
    for each it in m.disc.items
        seen[Str_Of(it.kind) + ":" + Str_Of(it.metaId)] = true
    end for
    fresh = []
    for each it in r.items
        k = Str_Of(it.kind) + ":" + Str_Of(it.metaId)
        if not seen.DoesExist(k)
            seen[k] = true
            fresh.Push(it)
        end if
    end for
    cat = Disc_Catalog()
    m.disc.skip = m.disc.skip + ToInt(r.count, 0)
    m.disc.more = fresh.Count() > 0 and cat <> invalid and Bool_Of(cat.skip, false)
    Disc_Append(fresh)
    if m.disc.items.Count() = 0
        m.discoverRows.visible = false
        title = L("No se encontró contenido")
        if Str_Of(r.error) <> "" and Str_Of(r.error) <> "ok" then title = title + chr(10) + Str_Of(r.error)
        m.discoverStatus.text = title + chr(10) + L("Prueba con otro género o catálogo")
        m.discoverStatus.visible = true
    end if
end sub

sub Disc_Append(fresh as object)
    if fresh.Count() = 0 then return
    root = m.discoverRows.content
    if root = invalid
        root = CreateObject("roSGNode", "ContentNode")
        m.discoverRows.content = root
    end if
    perRow = 7
    for each it in fresh
        m.disc.items.Push(it)
        row = invalid
        n = root.getChildCount()
        if n > 0 then row = root.getChild(n - 1)
        if row = invalid or row.getChildCount() >= perRow then row = root.createChild("ContentNode")
        Content_Item(row, it)
    end for
    if not m.discoverRows.visible
        m.discoverRows.visible = true
        m.discoverStatus.visible = false
        sizes = []
        heights = []
        for i = 0 to 0
            sizes.Push([200, 300])
            heights.Push(340)
        end for
        m.discoverRows.rowItemSize = sizes
        m.discoverRows.rowHeights = heights
    end if
end sub

sub onDiscoverFocused()
    m.lastAct = "onDiscoverFocused"
    Ambient_Poke()
    hideExpanded()
    focus = m.discoverRows.rowItemFocused
    root = m.discoverRows.content
    if type(focus) <> "roArray" or root = invalid then return
    if focus[0] >= root.getChildCount() - 2 and m.disc.more and not m.disc.loading then Disc_Load(false)
end sub

sub onDiscoverBar()
    m.lastAct = "onDiscoverBar"
    ev = m.discoverBar.event
    if ev = invalid then return
    if ev.type = "left"
        focusNav()
    else if ev.type = "down"
        if m.discoverRows.visible and m.discoverRows.content <> invalid and m.discoverRows.content.getChildCount() > 0
            m.discFocus = "rows"
            m.discoverRows.setFocus(true)
        end if
    else if ev.type = "pick"
        Disc_Pick(ev.id)
    end if
end sub

sub Disc_Pick(chip as string)
    items = []
    focus = 0
    title = ""
    if chip = "type"
        title = L("Tipo")
        kinds = Disc_Kinds()
        for i = 0 to kinds.Count() - 1
            if kinds[i] = m.disc.kind then focus = i
            items.Push({ id: kinds[i], label: TypePlural(kinds[i]), checked: kinds[i] = m.disc.kind })
        end for
    else if chip = "catalog"
        title = L("Catálogo")
        for each c in m.disc.cats
            if c.kind = m.disc.kind
                if c.key = m.disc.catKey then focus = items.Count()
                items.Push({ id: c.key, label: Str_Of(c.name) + "  ·  " + Str_Of(c.addon), checked: c.key = m.disc.catKey })
            end if
        end for
    else if chip = "genre"
        cat = Disc_Catalog()
        title = L("Género")
        if cat <> invalid then title = Disc_FilterLabel(cat)
        if cat = invalid or not Bool_Of(cat.needsExtra, false) then items.Push({ id: "__all", label: L("Predeterminado"), checked: m.disc.genre = "" })
        if cat <> invalid and type(cat.genres) = "roArray"
            for each g in cat.genres
                if g = m.disc.genre then focus = items.Count()
                items.Push({ id: g, label: g, checked: g = m.disc.genre })
            end for
        end if
    end if
    if items.Count() = 0 then return
    Sheet_Open({ title: title, items: items, focus: focus, style: "cards", width: 760 }, "discoverPick", { chip: chip })
end sub

function Disc_FilterLabel(cat as object) as string
    name = Str_Of(cat.filter)
    if name = "year" then return L("Año")
    if name = "" or name = "genre" then return L("Género")
    return UCase(Left(name, 1)) + Mid(name, 2)
end function

sub Disc_Chosen(chip as string, choice as string)
    if choice = ""
        focusCurrent()
        return
    end if
    if chip = "type"
        if choice <> m.disc.kind
            m.disc.kind = choice
            saved = Str_Of(St_Get("discoverCat_" + St_ActiveProfile().id, ""))
            pick = invalid
            for each c in m.disc.cats
                if c.kind = choice and (pick = invalid or c.key = saved) then pick = c
            end for
            if pick <> invalid then m.disc.catKey = pick.key
            m.disc.genre = ""
            Disc_Chips()
            Disc_Load(true)
        end if
    else if chip = "catalog"
        if choice <> m.disc.catKey
            m.disc.catKey = choice
            m.disc.genre = ""
            St_Set("discoverCat_" + St_ActiveProfile().id, choice)
            Disc_Chips()
            Disc_Load(true)
        end if
    else if chip = "genre"
        g = choice
        if g = "__all" then g = ""
        if g <> m.disc.genre
            m.disc.genre = g
            Disc_Chips()
            Disc_Load(true)
        end if
    end if
    m.discFocus = "bar"
    focusCurrent()
end sub

function Disc_Key(key as string) as boolean
    if m.discoverRows.isInFocusChain()
        if key = "up"
            m.discFocus = "bar"
            m.discoverBar.setFocus(true)
            return true
        end if
        if key = "left" or key = "back"
            focusNav()
            return true
        end if
        return false
    end if
    if key = "back"
        if Disc_Where() = "search"
            m.area = "page"
            showPage("search")
        else
            focusNav()
        end if
        return true
    end if
    return false
end function

sub Disc_Focus()
    if m.discFocus = "rows" and m.discoverRows.visible
        m.discoverRows.setFocus(true)
    else
        m.discFocus = "bar"
        m.discoverBar.setFocus(true)
    end if
end sub

sub Recent_Refresh()
    list = St_SearchHistory()
    show = list.Count() > 0 and Str_Of(m.keyboard.text).Trim() = "" and not searchHasResults()
    m.recent.items = list
    m.recent.visible = show
    if show
        m.searchStatus.visible = false
    else if m.searchFocus = "recent"
        m.searchFocus = "keyboard"
    end if
end sub

sub onRecentEvent()
    m.lastAct = "onRecentEvent"
    ev = m.recent.event
    if ev = invalid then return
    if ev.type = "left"
        m.searchFocus = "keyboard"
        m.keyboard.setFocus(true)
    else if ev.type = "clear"
        St_ClearSearches()
        m.searchFocus = "keyboard"
        Recent_Refresh()
        m.keyboard.setFocus(true)
        Search_Idle()
    else if ev.type = "remove"
        St_RemoveSearch(Str_Of(ev.query))
        Recent_Refresh()
        if not m.recent.visible
            m.searchFocus = "keyboard"
            m.keyboard.setFocus(true)
            Search_Idle()
        end if
    else if ev.type = "search"
        q = Str_Of(ev.query)
        St_AddSearch(q)
        m.keyboard.text = q
        m.searchFocus = "results"
        m.recent.visible = false
        runSearch(q)
    end if
end sub

sub Search_Idle()
    if m.recent.visible then return
    m.searchStatus.text = L("Escribe para buscar películas y series en tus addons.")
    m.searchStatus.visible = true
end sub


' ---- Migrado desde components/LiveUi.brs (Fase 3B: consolidacion de scope MainScene) ----
function Live_On() as boolean
    return App_Edition() = "iptv"
end function

sub Live_Setup()
    m.livePage = m.top.findNode("livePage")
    if m.livePage = invalid then return
    if not Live_On()
        m.livePage.getParent().removeChild(m.livePage)
        m.livePage = invalid
        return
    end if
    m.nav.live = true
    m.livePage.observeField("event", "onLiveEvent")
    m.reminderCard = m.top.findNode("reminderCard")
    m.remindTimer = m.top.findNode("remindTimer")
    if m.remindTimer <> invalid
        m.remindTimer.observeField("fire", "Live_CheckReminders")
        m.remindTimer.control = "start"
    end if
    if Live_Lists().Count() > 0 then m.livePage.reload = true
end sub

function Live_Lists() as object
    return Iptv_Lists()
end function

sub Live_SaveLists(list as object)
    Iptv_SaveLists(list)
    if m.livePage <> invalid then m.livePage.reload = true
end sub

sub Live_ShowPage(visible as boolean)
    if m.livePage = invalid then return
    m.livePage.visible = visible
    if m.livePage.active <> visible then m.livePage.active = visible
end sub

sub onLiveEvent()
    m.lastAct = "onLiveEvent"
    ev = m.livePage.event
    if ev = invalid then return
    action = Str_Of(ev.action)
    if action = "nav"
        focusNav()
    else if action = "toast"
        Toast_Show(Str_Of(ev.text))
    else if action = "vod"
        if m.page = "home" and not Bool_Of(m.detailsOpen, false) and not Bool_Of(m.settingsOpen, false) and not Bool_Of(m.liveWatchOn, false)
            loadHome()
        else
            m.needsReload = true
        end if
    else if action = "channels"
        Live_HomeRefresh()
        Live_HomeKick(true)
        if m.settingsOpen then refreshSettings()
        if Bool_Of(m.cwHad, false) and Bool_Of(ev.loaded, false) then Progress_Soon()
    else if action = "epg"
        if m.settingsOpen then refreshSettings()
        if Bool_Of(m.cwHad, false) and Bool_Of(ev.done, false)
            Live_HomeKick(true)
            Progress_Soon()
        end if
    else if action = "watch"
        m.liveWatchOn = Bool_Of(ev.on, false)
        m.nav.visible = not (Bool_Of(m.liveWatchOn, false) or Bool_Of(m.livePanelOn, false))
        if m.liveWatchOn and m.livePage.visible and not m.settingsOpen then m.livePage.setFocus(true)
    else if action = "panel"
        m.livePanelOn = Bool_Of(ev.on, false)
        m.nav.visible = not (Bool_Of(m.liveWatchOn, false) or Bool_Of(m.livePanelOn, false))
    else if action = "options"
        Live_OptionsSheet(ev)
    else if action = "remind"
        Live_RemindSheet(ev)
    else if action = "groupOptions"
        Live_GroupSheet(ev)
    else if action = "pin"
        Live_PinAsk(Str_Of(ev.group))
    end if
end sub

sub Live_GroupSheet(ev as object)
    items = []
    if Bool_Of(ev.fav, false) then items.Push({ id: "fav", label: L("Quitar de grupos favoritos") }) else items.Push({ id: "fav", label: L("Agregar a grupos favoritos") })
    items.Push({ id: "hide", label: L("Ocultar grupo") })
    if Bool_Of(ev.locked, false)
        items.Push({ id: "lock", label: L("Quitar el bloqueo con PIN") })
    else
        items.Push({ id: "lock", label: L("Bloquear con PIN") })
    end if
    items.Push({ id: "close", label: L("Cerrar") })
    Sheet_Open({ title: Str_Of(ev.group), items: items }, "liveGroup", ev)
end sub

sub Live_PinAsk(group as string)
    if Str_Of(Iptv_Prefs().pin) = ""
        m.livePage.command = { action: "unlock", group: group }
        return
    end if
    m.pinMode = "iptv"
    m.pinGroup = group
    m.pinPad.name = group
    m.pinPad.error = ""
    m.pinPad.working = false
    m.pinPad.visible = true
    m.pinPad.setFocus(true)
end sub

function Live_PinEntered() as boolean
    if Str_Of(m.pinMode) <> "iptv" then return false
    if m.pinPad.pin = "" then return true
    if m.pinPad.pin = Str_Of(Iptv_Prefs().pin)
        m.pinPad.visible = false
        m.pinMode = ""
        Live_FocusBack()
        m.livePage.command = { action: "unlock", group: Str_Of(m.pinGroup) }
    else
        m.pinPad.error = L("PIN incorrecto. Intenta de nuevo.")
    end if
    return true
end function

function Live_PinCancel() as boolean
    if Str_Of(m.pinMode) <> "iptv" then return false
    m.pinPad.visible = false
    m.pinMode = ""
    Live_FocusBack()
    return true
end function

sub Live_OptionsSheet(ev as object)
    key = Str_Of(ev.key)
    items = []
    if key <> ""
        if Bool_Of(ev.fav, false)
            items.Push({ id: "fav", label: L("Quitar de favoritos") })
        else
            items.Push({ id: "fav", label: L("Agregar a favoritos") })
        end if
    end if
    if Bool_Of(ev.watch, false)
        if type(ev.audio) = "roArray" and ev.audio.Count() > 1 then items.Push({ id: "audio", label: L("Audio") })
        items.Push({ id: "subs", label: L("Subtítulos") })
        if Bool_Of(ev.prev, false) then items.Push({ id: "prev", label: L("Canal anterior") })
        items.Push({ id: "screen", label: L("Pantalla") })
    end if
    if key <> ""
        items.Push({ id: "rename", label: L("Renombrar canal") })
        items.Push({ id: "hide", label: L("Ocultar canal") })
    end if
    items.Push({ id: "refresh", label: L("Actualizar canales y guía") })
    items.Push({ id: "close", label: L("Cerrar") })
    Sheet_Open({ title: Str_Of(ev.name), items: items }, "liveOpts", ev)
end sub

sub Live_FocusBack()
    if m.livePage <> invalid and m.page = "live" and not overlayOpen()
        m.area = "page"
        m.livePage.setFocus(true)
    else
        focusCurrent()
    end if
end sub

function Live_Sheet(handler as string, choice as string, data as dynamic) as boolean
    if handler = "liveOpts"
        if choice = "fav"
            m.livePage.command = { action: "fav", key: Str_Of(data.key) }
            if Bool_Of(data.fav, false) then Toast_Show(L("Quitado de favoritos.")) else Toast_Show(L("Agregado a favoritos."))
        else if choice = "refresh"
            m.livePage.command = { action: "refresh" }
        else if choice = "prev"
            m.livePage.command = { action: "previous" }
        else if choice = "rename"
            cur = Str_Of(data.name)
            showKeyboard("liveRename", L("Nombre del canal (déjalo vacío para usar el original: {n})").Replace("{n}", Str_Of(data.original)), cur, { key: Str_Of(data.key) })
            return true
        else if choice = "hide"
            m.livePage.command = { action: "hide", key: Str_Of(data.key) }
            Toast_Show(L("Canal oculto. Puedes volver a mostrarlo en Ajustes → TV en vivo."))
        else if choice = "audio"
            items = []
            for each a in data.audio
                items.Push({ id: Str_Of(a.id), label: Str_Of(a.label) })
            end for
            Sheet_Open({ title: L("Audio"), items: items }, "liveAudio", data)
            return true
        else if choice = "screen"
            if Screen_IsTv() then m.global.passStar = true
            Toast_Show(Screen_Hint(true))
        else if choice = "subs"
            items = [{ id: "off", label: L("Desactivados"), checked: Str_Of(data.captions) = "Off" or Str_Of(data.captions) = "" }]
            if type(data.subs) = "roArray"
                for each sb in data.subs
                    items.Push({ id: "t:" + Str_Of(sb.id), label: Str_Of(sb.label) })
                end for
            end if
            if items.Count() = 1 then items.Push({ id: "on", label: L("Activados") })
            Sheet_Open({ title: L("Subtítulos"), items: items }, "liveSubs", data)
            return true
        end if
        Live_FocusBack()
        return true
    end if
    if handler = "liveHome"
        key = Str_Of(data.key)
        pid = Str_Of(St_ActiveProfile().id)
        if choice = "watch"
            Live_Select(m.liveHomeItem)
            return true
        else if choice = "unrecent"
            out = []
            v = St_Get("iptvRecent_" + pid, invalid)
            if type(v) = "roArray"
                for each k in v
                    if k <> key then out.Push(k)
                end for
            end if
            St_Set("iptvRecent_" + pid, out)
            m.liveHomeData = invalid
            Live_HomeKick(true)
            Toast_Show(L("Quitado de canales recientes."))
        else if choice = "fav"
            if m.livePage <> invalid
                m.livePage.command = { action: "fav", key: key }
            else
                Live_HomeFavToggle(key)
                Live_HomeKick(true)
            end if
        end if
        Live_HomeRefresh()
        focusCurrent()
        return true
    end if
    if handler = "liveRemind"
        if choice = "set"
            list = Iptv_Reminders()
            list.Push({ k: Str_Of(data.key), t: Str_Of(data.title), a: ToInt(data.a, 0), ch: Str_Of(data.channel), l: Str_Of(data.logo) })
            Iptv_SaveReminders(list)
            m.livePage.command = { action: "reminders" }
            Toast_Show(L("Listo. Te avisaremos cuando esté por empezar."))
        else if choice = "unset"
            out = []
            for each r in Iptv_Reminders()
                if not (Str_Of(r.k) = Str_Of(data.key) and ToInt(r.a, 0) = ToInt(data.a, 0)) then out.Push(r)
            end for
            Iptv_SaveReminders(out)
            m.livePage.command = { action: "reminders" }
            Toast_Show(L("Recordatorio quitado."))
        else if choice = "watch"
            Live_FocusBack()
            m.livePage.command = { action: "play", key: Str_Of(data.key) }
            return true
        end if
        Live_FocusBack()
        return true
    end if
    if handler = "liveGroup"
        label = Str_Of(data.group)
        if choice = "fav" or choice = "hide"
            m.livePage.command = { action: "group", what: choice, group: label }
            if choice = "hide" then Toast_Show(L("Grupo oculto. Puedes volver a mostrarlo en Ajustes → TV en vivo."))
        else if choice = "lock"
            if Str_Of(Iptv_Prefs().pin) = ""
                Toast_Show(L("Primero pon un PIN en Ajustes → TV en vivo → PIN."))
            else
                m.livePage.command = { action: "group", what: "lock", group: label }
            end if
        end if
        Live_FocusBack()
        return true
    end if
    if handler = "liveScreen"
        if choice <> "" and choice <> "close" then m.livePage.command = { action: "screen", mode: choice }
        Live_FocusBack()
        return true
    end if
    if handler = "liveAudio"
        if choice <> "" then m.livePage.command = { action: "audio", track: choice }
        Live_FocusBack()
        return true
    end if
    if handler = "liveSubs"
        if choice = "off"
            m.livePage.command = { action: "captions", mode: "Off" }
        else if choice = "on"
            m.livePage.command = { action: "captions", mode: "On" }
        else if Left(choice, 2) = "t:"
            m.livePage.command = { action: "captions", mode: "On", track: Mid(choice, 3) }
        end if
        Live_FocusBack()
        return true
    end if
    if handler = "liveEpg"
        id = Str_Of(data.id)
        lists = Live_Lists()
        for each lst in lists
            if lst.id = id
                slots = Live_EpgList(Str_Of(lst.epg))
                if choice = "g1" or choice = "g2"
                    slot = 0
                    if choice = "g2" then slot = 1
                    cur = ""
                    if slots.Count() > slot then cur = slots[slot]
                    if cur = "" then cur = "http://"
                    title = L("Guía {n} (XMLTV, .xml o .xml.gz)").Replace("{n}", (slot + 1).ToStr())
                    showKeyboard("liveEpgEdit", title, cur, { id: id, slot: slot })
                    return true
                else if choice = "rm1" or choice = "rm2"
                    keep = []
                    for k = 0 to slots.Count() - 1
                        if not ((choice = "rm1" and k = 0) or (choice = "rm2" and k = 1)) then keep.Push(slots[k])
                    end for
                    lst.epg = keep.Join(",")
                else if choice = "add"
                    lst.epgAdd = not Bool_Of(lst.epgAdd, false)
                else if choice = "auto"
                    lst.epg = ""
                    lst.epgAdd = false
                end if
            end if
        end for
        if choice <> "close" and choice <> ""
            Live_SaveLists(lists)
            refreshSettings()
        end if
        focusCurrent()
        return true
    end if
    if handler = "liveList"
        id = Str_Of(data.id)
        lists = Live_Lists()
        out = []
        for each lst in lists
            if lst.id = id
                if choice = "toggle"
                    lst.on = lst.on = false
                    out.Push(lst)
                else if choice = "auto"
                    lst.epg = ""
                    out.Push(lst)
                else if choice = "share"
                    out.Push(lst)
                    Live_ShareSheet(lst, 0)
                else if choice = "epg"
                    out.Push(lst)
                    Live_EpgSheet(lst)
                else if choice <> "remove"
                    out.Push(lst)
                end if
            else
                out.Push(lst)
            end if
        end for
        if choice = "toggle" or choice = "remove" or choice = "auto"
            Live_SaveLists(out)
            refreshSettings()
            focusCurrent()
        else if choice <> "epg" and choice <> "share"
            focusCurrent()
        end if
        return true
    end if
    if handler = "liveShare"
        id = Str_Of(data.id)
        if choice = "close" or choice = ""
            refreshSettings()
            focusCurrent()
            return true
        end if
        lists = Live_Lists()
        target = invalid
        for each lst in lists
            if lst.id = id then target = lst
        end for
        if target = invalid
            focusCurrent()
            return true
        end if
        Iptv_ToggleShare(target, choice)
        Live_SaveLists(lists)
        idx = 0
        i = 0
        for each p in St_Profiles()
            if Str_Of(p.id) <> Str_Of(target.owner)
                if Str_Of(p.id) = choice then idx = i
                i = i + 1
            end if
        end for
        Live_ShareSheet(target, idx)
        return true
    end if
    return false
end function

sub Live_ShareSheet(lst as object, focus as integer)
    owner = Str_Of(lst.owner)
    items = []
    for each p in St_Profiles()
        pid = Str_Of(p.id)
        if pid <> owner then items.Push({ id: pid, label: Str_Of(p.name), checked: Iptv_SharedWith(lst, pid) })
    end for
    if items.Count() = 0
        showMessage(Str_Of(lst.name), L("No hay otros perfiles. Crea uno en Ajustes > Perfiles."))
        return
    end if
    items.Push({ id: "close", label: L("Listo") })
    Sheet_Open({ title: L("Compartir con perfiles"), subtitle: L("Elige qué perfiles pueden ver la lista {n}.").Replace("{n}", Str_Of(lst.name)), items: items, focus: focus }, "liveShare", { id: Str_Of(lst.id) })
end sub

function Live_Sections() as object
    sec = { id: "live", label: L("TV en vivo"), subtitle: L("Listas M3U y cuentas Xtream"), rows: [] }
    sec.rows.Push(Set_Header(L("Listas")))
    lists = Live_Lists()
    if lists.Count() = 0 then sec.rows.Push(Set_Info("liveNone", L("Todavía no hay listas."), L("Agrega una lista M3U o una cuenta Xtream para ver canales en vivo con su guía."), ""))
    for each lst in lists
        kind = "M3U"
        if Str_Of(lst.type) = "xtream" then kind = "Xtream"
        status = L("Activada")
        if lst.on = false then status = L("Desactivada")
        desc = kind + "  ·  " + Str_Of(lst.url) + Str_Of(lst.server)
        if not Iptv_Mine(lst)
            desc = desc + chr(10) + L("Compartida por {p}").Replace("{p}", Iptv_OwnerName(lst))
        else if Iptv_ShareNames(lst) <> ""
            desc = desc + chr(10) + L("Compartida con {p}").Replace("{p}", Iptv_ShareNames(lst))
        end if
        if Str_Of(lst.epg) <> "" then desc = desc + chr(10) + L("Guía: {u}").Replace("{u}", Str_Of(lst.epg))
        sec.rows.Push(Set_Row("liveList:" + lst.id, Str_Of(lst.name), desc, status))
    end for
    sec.rows.Push(Set_Header(L("Agregar")))
    sec.rows.Push(Set_Row("liveAdd:m3u", L("Lista M3U"), L("Escribe la dirección de tu lista .m3u o .m3u8. Si trae guía, se usa sola."), ""))
    sec.rows.Push(Set_Row("liveAdd:xtream", L("Cuenta Xtream"), L("Servidor, usuario y contraseña de tu proveedor. La guía se carga sola."), ""))
    sec.rows.Push(Set_Header(L("Guía (EPG)")))
    if m.liveStats = invalid or m.liveStats.pid <> Iptv_Pid() then m.liveStats = { pid: Iptv_Pid(), epgs: ParseJson(ReadAsciiFile("cachefs:/iptv_epgs_" + Iptv_Pid() + ".json")), stat: ParseJson(ReadAsciiFile("cachefs:/iptv_epgstat_" + Iptv_Pid() + ".json")) }
    epgs = m.liveStats.epgs
    if type(epgs) <> "roAssociativeArray" then epgs = {}
    stat = m.liveStats.stat
    stats = {}
    if type(stat) = "roAssociativeArray" and type(stat.stats) = "roAssociativeArray" then stats = stat.stats
    for each lst in lists
        info = epgs[lst.id]
        urls = Iptv_GuideUrls(lst, info)
        slots = Live_EpgList(Str_Of(lst.epg))
        lines = []
        status = ""
        if urls.Count() = 0 and type(info) = "roAssociativeArray" and Bool_Of(info.short, false)
            lines.Push(L("Lista grande: la guía se carga canal por canal mientras navegas."))
            status = L("Por canal")
        else if urls.Count() = 0
            if type(info) = "roAssociativeArray" then lines.Push(L("Esta lista no trae guía. Puedes poner la dirección de una guía XMLTV.")) else lines.Push(L("Se ve cuando se carguen los canales."))
            status = L("Sin guía")
        else
            if slots.Count() = 0
                status = L("De la lista")
            else if Bool_Of(lst.epgAdd, false)
                status = L("Personalizada + de la lista")
            else
                status = L("Personalizada")
            end if
            k = 0
            for each u in urls
                k = k + 1
                line = k.ToStr() + ". " + Live_GuideName(u)
                st = stats[u]
                if type(st) = "roAssociativeArray"
                    if ToInt(st.n, -1) < 0
                        line = line + "  ·  " + L("No se pudo cargar esta guía.")
                    else
                        line = line + "  ·  " + L("{n} programas cargados en {c} canales").Replace("{n}", ToInt(st.n, 0).ToStr()).Replace("{c}", ToInt(st.ch, 0).ToStr())
                        if Bool_Of(st.cut, false) then line = line + "  ·  " + L("llegó incompleta")
                    end if
                end if
                lines.Push(line)
            end for
        end if
        sec.rows.Push(Set_Row("liveEpg:" + lst.id, L("Guía de {n}").Replace("{n}", Str_Of(lst.name)), lines.Join(chr(10)), status))
    end for
    sec.rows.Push(Set_Row("liveRefresh", L("Actualizar canales y guía"), L("Vuelve a descargar las listas y la guía ahora."), ""))
    pr = Iptv_Prefs()
    sec.rows.Push(Set_Header(L("Cómo se ve la guía")))
    sec.rows.Push(Set_Row("liveSet:size", L("Tamaño de la guía"), L("Compacta muestra más canales a la vez; Grande, letras más grandes."), Live_SizeName(Str_Of(pr.size))))
    sec.rows.Push(Set_Toggle("liveSet:nums", L("Números de canal"), "", Bool_Of(pr.nums, true)))
    sec.rows.Push(Set_Toggle("liveSet:logos", L("Logos de los canales"), "", Bool_Of(pr.logos, true)))
    sec.rows.Push(Set_Toggle("liveSet:names", L("Nombres de los canales"), "", Bool_Of(pr.names, true)))
    sec.rows.Push(Set_Toggle("liveSet:twoLine", L("Nombres en dos líneas"), L("Para nombres largos."), Bool_Of(pr.twoLine, false)))
    sec.rows.Push(Set_Toggle("liveSet:times", L("Horario en cada programa"), "", Bool_Of(pr.times, true)))
    sec.rows.Push(Set_Toggle("liveSet:nowLine", L("Línea de la hora actual"), "", Bool_Of(pr.nowLine, true)))
    sec.rows.Push(Set_Toggle("liveSet:markPlaying", L("Marcar el canal que se está viendo"), L("Un borde rojo en el canal que suena."), Bool_Of(pr.markPlaying, true)))
    sec.rows.Push(Set_Toggle("liveSet:tmdbArt", L("Imágenes de películas y series"), L("Si la guía no trae imagen, la busca en TMDB por el título del programa. Necesita tu clave de TMDB."), Bool_Of(pr.tmdbArt, true)))
    sec.rows.Push(Set_Toggle("liveSet:preview", L("Vista previa"), L("Reproduce el canal en la esquina al quedarte en él."), Bool_Of(pr.preview, true)))
    sec.rows.Push(Set_Header(L("Al abrir TV en vivo")))
    sec.rows.Push(Set_Toggle("liveSet:lastGroup", L("Abrir en el último grupo"), "", Bool_Of(pr.lastGroup, true)))
    sec.rows.Push(Set_Toggle("liveSet:startLast", L("Empezar en el último canal"), L("Abre directo en pantalla completa el último canal que viste."), Bool_Of(pr.startLast, false)))
    sec.rows.Push(Set_Header(L("Reproducción")))
    sec.rows.Push(Set_Toggle("liveSet:reconnect", L("Reconectar solo"), L("Si el canal se corta o se congela, vuelve a conectarse."), Bool_Of(pr.reconnect, true)))
    sec.rows.Push(Set_Toggle("liveSet:backup", L("Cambiar a otra opción si falla"), L("Si el canal tiene varias opciones y una no funciona, pasa sola a la siguiente."), Bool_Of(pr.backup, true)))
    sec.rows.Push(Set_Toggle("liveSet:rememberTracks", L("Recordar audio y subtítulos de cada canal"), "", Bool_Of(pr.rememberTracks, true)))
    sec.rows.Push(Set_Toggle("liveSet:reverseZap", L("Invertir Arriba y Abajo"), L("Arriba baja de canal y Abajo sube."), Bool_Of(pr.reverseZap, false)))
    sec.rows.Push(Set_Row("liveSet:barSecs", L("Tiempo de la barra del canal"), L("Cuánto se queda la información al cambiar de canal."), ToInt(pr.barSecs, 6).ToStr() + " s"))
    sec.rows.Push(Set_Header(L("Actualización y hora")))
    sec.rows.Push(Set_Row("liveSet:listHours", L("Actualizar las listas cada"), "", ToInt(pr.listHours, 12).ToStr() + " h"))
    sec.rows.Push(Set_Row("liveSet:epgHours", L("Actualizar la guía cada"), "", ToInt(pr.epgHours, 6).ToStr() + " h"))
    sec.rows.Push(Set_Row("liveSet:epgShift", L("Ajustar la hora de la guía"), L("Si los programas salen adelantados o atrasados."), Live_ShiftName(ToInt(pr.epgShift, 0))))
    sec.rows.Push(Set_Header(L("Canales")))
    hid = Iptv_Store("Hidden").Count() + Iptv_Store("HiddenGroups").Count()
    sec.rows.Push(Set_Row("liveUnhide", L("Canales y grupos ocultos"), L("Elige para volver a mostrarlos todos. Para ocultar, presiona * en un canal o en un grupo."), hid.ToStr()))
    pinState = L("Sin PIN")
    if Str_Of(pr.pin) <> "" then pinState = L("Activado")
    sec.rows.Push(Set_Row("livePin", L("PIN"), L("Para bloquear grupos. En la lista de grupos, presiona * en un grupo y elige Bloquear con PIN."), pinState))
    return sec
end function

function Live_SizeName(v as string) as string
    if v = "compact" then return L("Compacta")
    if v = "large" then return L("Grande")
    return L("Normal")
end function

function Live_ShiftName(mins as integer) as string
    if mins = 0 then return L("Sin cambio")
    sign = "+"
    if mins < 0 then sign = "-"
    a = Abs(mins)
    h = Int(a / 60)
    mm = a mod 60
    txt = sign + h.ToStr() + " h"
    if mm > 0 then txt = txt + " " + mm.ToStr() + " min"
    return txt
end function

sub Live_PrefsChanged()
    if m.livePage <> invalid then m.livePage.command = { action: "prefs" }
    refreshSettings()
end sub

function Live_Cycle(list as object, cur as dynamic) as dynamic
    for i = 0 to list.Count() - 1
        if Str_Of(list[i]) = Str_Of(cur) then return list[(i + 1) mod list.Count()]
    end for
    return list[0]
end function

function Live_Row(row as string) as boolean
    if Left(row, 8) = "liveSet:"
        name = Mid(row, 9)
        pr = Iptv_Prefs()
        if name = "size"
            Iptv_SetPref(name, Live_Cycle(["compact", "normal", "large"], pr.size))
        else if name = "barSecs"
            Iptv_SetPref(name, Live_Cycle([3, 6, 10, 15], ToInt(pr.barSecs, 6)))
        else if name = "listHours"
            Iptv_SetPref(name, Live_Cycle([6, 12, 24, 48], ToInt(pr.listHours, 12)))
        else if name = "epgHours"
            Iptv_SetPref(name, Live_Cycle([3, 6, 12, 24], ToInt(pr.epgHours, 6)))
        else if name = "epgShift"
            Iptv_SetPref(name, Live_Cycle([0, 30, 60, 90, 120, 180, -180, -120, -90, -60, -30], ToInt(pr.epgShift, 0)))
        else
            Iptv_SetPref(name, not Bool_Of(pr[name], Bool_Of(Iptv_PrefDefaults()[name], false)))
        end if
        Live_PrefsChanged()
        return true
    end if
    if row = "liveUnhide"
        if m.livePage <> invalid then m.livePage.command = { action: "unhideAll" } else Iptv_SaveStore("Hidden", {})
        Toast_Show(L("Se muestran otra vez todos los canales y grupos."))
        refreshSettings()
        return true
    end if
    if row = "livePin"
        showKeyboard("livePinSet", L("PIN de 4 a 8 números (déjalo vacío para quitarlo)"), "", {})
        return true
    end if
    if Left(row, 8) = "liveAdd:"
        kind = Mid(row, 9)
        m.liveForm = { type: kind }
        if kind = "xtream"
            showKeyboard("liveServer", L("Servidor (por ejemplo http://proveedor.com:8080)"), "http://", {})
        else
            showKeyboard("liveUrl", L("Dirección de la lista M3U"), "http://", {})
        end if
        return true
    end if
    if Left(row, 9) = "liveList:"
        id = Mid(row, 10)
        for each lst in Live_Lists()
            if lst.id = id
                if Iptv_Mine(lst)
                    toggle = L("Desactivar")
                    if lst.on = false then toggle = L("Activar")
                    share = L("Compartir con perfiles")
                    items = [{ id: "toggle", label: toggle }, { id: "share", label: share }, { id: "epg", label: L("Cambiar guía (XMLTV)") }, { id: "remove", label: L("Quitar lista"), danger: true }, { id: "close", label: L("Cerrar") }]
                    Sheet_Open({ title: Str_Of(lst.name), items: items }, "liveList", { id: id })
                else
                    Sheet_Open({ title: Str_Of(lst.name), subtitle: L("Compartida por {p}").Replace("{p}", Iptv_OwnerName(lst)) + chr(10) + L("Solo ese perfil puede cambiarla."), items: [{ id: "close", label: L("Cerrar") }] }, "liveList", { id: id })
                end if
            end if
        end for
        return true
    end if
    if Left(row, 8) = "liveEpg:"
        id = Mid(row, 9)
        for each lst in Live_Lists()
            if lst.id = id
                if Iptv_Mine(lst)
                    Live_EpgSheet(lst)
                else
                    showMessage(L("Guía (EPG)"), L("Solo ese perfil puede cambiarla."))
                end if
            end if
        end for
        return true
    end if
    if row = "liveRefresh"
        if m.livePage <> invalid then m.livePage.command = { action: "refresh" }
        Toast_Show(L("Actualizando canales y guía..."))
        return true
    end if
    return false
end function

function Live_Host(url as string) as string
    a = url
    p = Instr(1, a, "://")
    if p > 0 then a = Mid(a, p + 3)
    s = Instr(1, a, "/")
    if s > 0 then a = Left(a, s - 1)
    c = Instr(1, a, "@")
    if c > 0 then a = Mid(a, c + 1)
    return a
end function

function Live_Keyboard(kind as string, text as string, data as dynamic) as boolean
    if kind = "liveRename"
        m.livePage.command = { action: "rename", key: Str_Of(data.key), name: text }
        Live_FocusBack()
        return true
    end if
    if kind = "livePinSet"
        pin = text.Trim()
        ok = Len(pin) >= 4 and Len(pin) <= 8
        for i = 1 to Len(pin)
            ch = Mid(pin, i, 1)
            if ch < "0" or ch > "9" then ok = false
        end for
        if pin = ""
            Iptv_SetPref("pin", "")
            Toast_Show(L("PIN quitado."))
        else if ok
            Iptv_SetPref("pin", pin)
            Toast_Show(L("PIN guardado."))
        else
            Toast_Show(L("El PIN debe tener de 4 a 8 números."))
        end if
        Live_PrefsChanged()
        return true
    end if
    if kind = "liveUrl"
        m.liveForm.url = text.Trim()
        showKeyboard("liveName", L("Nombre de la lista"), Live_Host(m.liveForm.url), {})
        return true
    end if
    if kind = "liveServer"
        m.liveForm.server = text.Trim()
        showKeyboard("liveUser", L("Usuario"), "", {})
        return true
    end if
    if kind = "liveUser"
        m.liveForm.user = text.Trim()
        showKeyboard("livePass", L("Contraseña"), "", {})
        return true
    end if
    if kind = "livePass"
        m.liveForm.pass = text.Trim()
        showKeyboard("liveName", L("Nombre de la lista"), Live_Host(Str_Of(m.liveForm.server)), {})
        return true
    end if
    if kind = "liveName"
        f = m.liveForm
        if f = invalid then return true
        name = text.Trim()
        if name = "" then name = L("Mi lista")
        entry = { id: CreateObject("roDeviceInfo").GetRandomUUID(), type: Str_Of(f.type), name: name, url: Str_Of(f.url), server: Str_Of(f.server), user: Str_Of(f.user), pass: Str_Of(f.pass), epg: "", on: true, owner: Iptv_Pid(), shared: false }
        if (entry.type = "xtream" and (entry.server = "" or entry.user = "")) or (entry.type <> "xtream" and entry.url = "")
            showMessage(L("TV en vivo"), L("Faltan datos de la lista."))
            return true
        end if
        lists = Live_Lists()
        lists.Push(entry)
        Live_SaveLists(lists)
        m.liveForm = invalid
        refreshSettings()
        Toast_Show(L("Lista agregada. Cargando canales..."))
        focusCurrent()
        return true
    end if
    if kind = "liveEpgEdit"
        id = Str_Of(data.id)
        slot = ToInt(data.slot, -1)
        url = text.Trim()
        if LCase(url) = "http://" or LCase(url) = "https://" then url = ""
        lists = Live_Lists()
        for each lst in lists
            if lst.id = id
                if slot < 0
                    lst.epg = url
                else
                    slots = Live_EpgList(Str_Of(lst.epg))
                    while slots.Count() <= slot
                        slots.Push("")
                    end while
                    slots[slot] = url
                    keep = []
                    for each u in slots
                        if u <> "" then keep.Push(u)
                    end for
                    lst.epg = keep.Join(",")
                end if
            end if
        end for
        Live_SaveLists(lists)
        refreshSettings()
        focusCurrent()
        return true
    end if
    return false
end function

sub Live_HomeFavToggle(key as string)
    if key = "" then return
    cur = Iptv_HomeFavOrder()
    out = []
    found = false
    for each k in cur
        if k = key then found = true else out.Push(k)
    end for
    if not found then out.Push(key)
    St_Set("iptvFavs_" + Str_Of(St_ActiveProfile().id), out)
end sub

sub Live_HomeKick(force as boolean)
    if not Live_On() or App_Lite() then return
    if Iptv_Lists().Count() = 0 then return
    key = Str_Of(St_ActiveProfile().id) + "|" + Iptv_HomeSig()
    if m.liveHomeTask <> invalid
        if force then m.liveHomePending = true
        return
    end if
    if not force and Str_Of(m.liveHomeKickKey) = key then return
    m.liveHomeKickKey = key
    m.liveHomeTask = CreateObject("roSGNode", "IptvTask")
    if m.liveHomeTask = invalid then return
    m.liveHomeTask.mode = "home"
    m.liveHomeTask.observeField("result", "onLiveHomeDone")
    m.liveHomeTask.control = "RUN"
end sub

sub onLiveHomeDone(event as object)
    task = event.getRoSGNode()
    if m.liveHomeTask = invalid or not task.isSameNode(m.liveHomeTask) then return
    try
        task.unobserveField("result")
        task.control = "STOP"
    catch e
    end try
    m.liveHomeTask = invalid
    r = task.result
    if type(r) = "roAssociativeArray" and Bool_Of(r.ok, false)
        St_FileIndexSet("iptv_home_" + Str_Of(St_ActiveProfile().id), Iptv_HomeCachePath())
    end if
    m.liveHomeData = Iptv_HomeCacheRead()
    m.liveHomeCachePid = Str_Of(St_ActiveProfile().id)
    if m.page = "home" then Live_HomeRefresh()
    if Bool_Of(m.liveHomePending, false)
        m.liveHomePending = false
        Live_HomeKick(true)
    end if
end sub

function Live_HomeRows() as object
    out = []
    if App_Lite() then return out
    data = invalid
    if m.livePage <> invalid
        data = m.livePage.callFunc("Live_HomeData", invalid)
    else
        pid = Str_Of(St_ActiveProfile().id)
        if m.liveHomeData = invalid or Str_Of(m.liveHomeCachePid) <> pid
            m.liveHomeData = Iptv_HomeCacheRead()
            m.liveHomeCachePid = pid
        end if
        data = m.liveHomeData
        Live_HomeKick(false)
    end if
    if type(data) <> "roAssociativeArray" then return out
    if type(data.favs) = "roArray" and data.favs.Count() > 0 then out.Push(Live_HomeRowOf(L("Canales favoritos"), data.favs))
    if type(data.recent) = "roArray" and data.recent.Count() > 0 then out.Push(Live_HomeRowOf(L("Canales recientes"), data.recent))
    return out
end function

function Live_HomeRowOf(title as string, list as object) as object
    row = CreateObject("roSGNode", "ContentNode")
    row.title = title
    row.addFields({ shape: "landscape", key: "live" })
    for each c in list
        it = row.createChild("ContentNode")
        name = Str_Of(c.n)
        it.title = name
        it.HDPosterUrl = Str_Of(c.l)
        line = L("TV en vivo")
        if Str_Of(c.g) <> "" then line = line + "  ·  " + Str_Of(c.g)
        desc = ""
        if Str_Of(c.now) <> ""
            desc = L("Ahora") + ": " + Str_Of(c.now)
            if Str_Of(c.left) <> "" then desc = desc + "  ·  " + Str_Of(c.left)
            if Str_Of(c.next) <> "" then desc = desc + "  ·  " + L("Sigue") + ": " + Str_Of(c.next)
            if Str_Of(c.d) <> "" then desc = desc + chr(10) + Str_Of(c.d)
        else
            desc = L("Canal en vivo") + " — " + name + "."
        end if
        bg = Str_Of(c.backdrop)
        pct = ToInt(c.pct, -1)
        progress = 0.0
        if pct > 0 then progress = pct / 100.0
        it.addFields({ itemType: "folder", channelKey: Str_Of(c.k), background: bg, logo: Str_Of(c.l), metaLine: line, heroDescription: desc, hideTitle: false, progress: progress })
    end for
    return row
end function

sub Live_HomeInsert(content as object, rows = invalid as dynamic)
    if content = invalid then return
    for i = content.getChildCount() - 1 to 0 step -1
        rw = content.getChild(i)
        if rw.hasField("key") and Str_Of(rw.key) = "live" then content.removeChildIndex(i)
    end for
    if rows = invalid then rows = Live_HomeRows()
    m.liveHomeSig = Live_HomeSig(rows)
    if rows.Count() = 0 then return
    at = 0
    for i = 0 to content.getChildCount() - 1
        rw = content.getChild(i)
        if Cw_IsRow(rw) or (rw.hasField("shape") and rw.shape = "hero") then at = i + 1 else exit for
    end for
    for each row in rows
        content.insertChild(row, at)
        at = at + 1
    end for
end sub

function Live_HomeSig(rows as object) as string
    parts = []
    for each row in rows
        parts.Push(Str_Of(row.title))
        for i = 0 to row.getChildCount() - 1
            it = row.getChild(i)
            parts.Push(Str_Of(it.channelKey) + "|" + Str_Of(it.heroDescription) + "|" + Str_Of(it.HDPosterUrl))
        end for
    end for
    return parts.Join(Chr(10))
end function

function Live_HomeOnly() as boolean
    rows = Live_HomeRows()
    if rows.Count() = 0 then return false
    content = CreateObject("roSGNode", "ContentNode")
    Home_Show(content)
    return true
end function

sub Live_HomeRefresh()
    pt = CreateObject("roTimespan")
    m.lastAct = "Live_HomeRefresh"
    Live_HomeRefresh_Run()
    Perf_Log("Live_HomeRefresh", pt)
end sub

sub Live_HomeRefresh_Run()
    if m.homeRows = invalid then return
    content = m.homeRows.content
    if content = invalid or content.getChildCount() = 0
        if m.emptyState.visible then Live_HomeOnly()
        return
    end if
    focus = m.homeRows.rowItemFocused
    had = false
    for i = 0 to content.getChildCount() - 1
        rw = content.getChild(i)
        if rw.hasField("key") and Str_Of(rw.key) = "live" then had = true
    end for
    rows = Live_HomeRows()
    if rows.Count() = 0 and not had then return
    if had and Live_HomeSig(rows) = Str_Of(m.liveHomeSig) then return
    Live_HomeInsert(content, rows)
    applyRowSizes(m.homeRows)
    if type(focus) = "roArray" and focus.Count() >= 2 and m.homeRows.isInFocusChain() then m.homeRows.jumpToRowItem = focus
end sub

function Live_Select(item as object) as boolean
    if not item.hasField("channelKey") then return false
    if m.livePage = invalid then Live_Ensure()
    if m.livePage = invalid then return false
    key = Str_Of(item.channelKey)
    if key = "" then return false
    m.area = "page"
    showPage("live")
    m.livePage.command = { action: "play", key: key }
    return true
end function

function Live_EpgList(text as string) as object
    out = []
    flat = text.Replace(chr(10), ",").Replace(chr(13), ",").Replace(" ", ",").Replace(";", ",")
    for each part in flat.Split(",")
        u = part.Trim()
        if u <> "" then out.Push(u)
    end for
    return out
end function

sub Live_EpgSheet(lst as object)
    slots = Live_EpgList(Str_Of(lst.epg))
    items = []
    if slots.Count() > 0
        items.Push({ id: "g1", label: L("Guía 1") + ":  " + Live_GuideName(slots[0]) })
    else
        items.Push({ id: "g1", label: L("Poner guía 1") })
    end if
    if slots.Count() > 1
        items.Push({ id: "g2", label: L("Guía 2") + ":  " + Live_GuideName(slots[1]) })
        items.Push({ id: "rm2", label: L("Quitar guía 2"), danger: true })
    else if slots.Count() = 1
        items.Push({ id: "g2", label: L("Agregar guía 2") })
        items.Push({ id: "rm1", label: L("Quitar guía 1"), danger: true })
    end if
    if slots.Count() > 0
        items.Push({ id: "add", label: L("Usar también la guía de la lista"), checked: Bool_Of(lst.epgAdd, false) })
        items.Push({ id: "auto", label: L("Usar solo la guía de la lista") })
    end if
    items.Push({ id: "close", label: L("Cerrar") })
    sub1 = L("Puedes usar dos guías a la vez. Los canales toman sus programas de la guía que los tenga.")
    Sheet_Open({ title: L("Guía de {n}").Replace("{n}", Str_Of(lst.name)), subtitle: sub1, items: items }, "liveEpg", { id: lst.id })
end sub

function Live_GuideName(url as string) as string
    host = Live_Host(url)
    path = url
    q = Instr(1, path, "?")
    if q > 0 then path = Left(path, q - 1)
    parts = path.Split("/")
    last = ""
    if parts.Count() > 3 then last = parts[parts.Count() - 1]
    if last = "" then return host
    return host + "  ·  " + last
end function

sub Live_RemindSheet(ev as object)
    items = []
    if Bool_Of(ev.set, false) then items.Push({ id: "unset", label: L("Quitar recordatorio") }) else items.Push({ id: "set", label: L("Recordarme cuando empiece") })
    if not Bool_Of(ev.inWatch, false) then items.Push({ id: "watch", label: L("Ver el canal ahora") })
    items.Push({ id: "close", label: L("Cerrar") })
    sub1 = Str_Of(ev.channel) + "  ·  " + Live_ClockAt(ToInt(ev.a, 0))
    Sheet_Open({ title: Str_Of(ev.title), subtitle: sub1, items: items }, "liveRemind", ev)
end sub

function Live_ClockAt(t as integer) as string
    d = CreateObject("roDateTime")
    d.FromSeconds(t)
    d.ToLocalTime()
    return Fmt_Clock(d)
end function

sub Live_CheckReminders()
    m.lastAct = "Live_CheckReminders"
    list = Iptv_Reminders()
    if list.Count() = 0 then return
    now = CreateObject("roDateTime").AsSeconds()
    keep = []
    changed = false
    for each r in list
        a = ToInt(r.a, 0)
        if now >= a - 90
            changed = true
            if now < a + 600 and m.reminderCard <> invalid
                m.reminderCard.show = { head: L("Está por comenzar"), title: Str_Of(r.t), line: Str_Of(r.ch) + "  ·  " + Live_ClockAt(a), logo: Str_Of(r.l) }
            end if
        else
            keep.Push(r)
        end if
    end for
    if changed
        Iptv_SaveReminders(keep)
        if m.livePage <> invalid then m.livePage.command = { action: "reminders" }
    end if
end sub

function Live_HomeSheet(item as object) as boolean
    key = Str_Of(item.channelKey)
    m.liveHomeItem = item
    pid = Str_Of(St_ActiveProfile().id)
    isFav = false
    v = St_Get("iptvFavs_" + pid, invalid)
    if type(v) = "roArray"
        for each k in v
            if k = key then isFav = true
        end for
    end if
    inRecent = false
    v = St_Get("iptvRecent_" + pid, invalid)
    if type(v) = "roArray"
        for each k in v
            if k = key then inRecent = true
        end for
    end if
    items = [{ id: "watch", label: L("Ver el canal ahora") }]
    if isFav then items.Push({ id: "fav", label: L("Quitar de favoritos") }) else items.Push({ id: "fav", label: L("Agregar a favoritos") })
    if inRecent then items.Push({ id: "unrecent", label: L("Quitar de canales recientes") })
    items.Push({ id: "close", label: L("Cerrar") })
    Sheet_Open({ title: Str_Of(item.title), items: items, style: "tv" }, "liveHome", { key: key })
    return true
end function

