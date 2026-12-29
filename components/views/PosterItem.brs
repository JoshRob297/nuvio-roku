sub init()
    m.frame = m.top.findNode("frame")
    m.name = m.top.findNode("name")
    m.capsHolder = m.top.findNode("capsHolder")
    m.art = m.top.findNode("art")
    m.shade = m.top.findNode("shade")
    m.cw = m.top.findNode("cw")
    m.badgeBg = m.top.findNode("badgeBg")
    m.badge = m.top.findNode("badge")
    m.kicker = m.top.findNode("kicker")
    m.cardTitle = m.top.findNode("cardTitle")
    m.cardSub = m.top.findNode("cardSub")
    m.track = m.top.findNode("track")
    m.bar = m.top.findNode("bar")
    m.ring = m.top.findNode("ring")
    m.watched = m.top.findNode("watched")
    m.watchedDot = m.top.findNode("watchedDot")
    m.seenRow = false
    m.body = m.top.findNode("body")
    m.under = m.body.createChild("Label")
    m.under.font = "font:SmallestSystemFont"
    m.under.font.size = 22
    m.under.color = "0xC9C9D6FF"
    m.under.maxLines = 1
    m.under.height = 32
    m.under.visible = false
    paintRing()
    m.global.observeField("accent", "paintRing")
    if m.global.hasField("expandShift") then m.global.observeField("expandShift", "applyShift")
    m.badge.font.size = 19
    m.kicker.font.size = 22
    m.cardTitle.font.size = 27
    m.cardSub.font.size = 22
    m.landscape = false
    m.reported = false
    m.art.observeField("loadStatus", "onArtStatus")
    m.backdropMode = false
    m.logoArt = invalid
    if m.global <> invalid and m.global.hasField("alwaysBackdropLogo") then m.global.observeField("alwaysBackdropLogo", "onLookChange")
end sub

function Look_BackdropEnabled() as boolean
    if m.global = invalid then return false
    if not m.global.hasField("alwaysBackdropLogo") then return false
    return m.global.alwaysBackdropLogo = true
end function

function Is_Backdrop_Card(item as object) as boolean
    if not m.landscape then return false
    if not Look_BackdropEnabled() then return false
    if item.hasField("heroCard") then return false
    kind = fieldOf(item, "itemType")
    if kind = "folder" or kind = "seeall" then return false
    if fieldOf(item, "channelKey") <> "" then return false
    if item.hasField("cwAt") then return false
    if fieldOf(item, "background") = "" then return false
    return true
end function

function Art_Url(item as object) as string
    if m.backdropMode
        bg = fieldOf(item, "background")
        if bg <> "" then return bg
    end if
    return item.HDPosterUrl
end function

function Logo_Node() as object
    if m.logoArt <> invalid then return m.logoArt
    if m.cw = invalid then return invalid
    p = m.cw.createChild("Poster")
    if p = invalid then return invalid
    p.loadDisplayMode = "scaleToFit"
    p.visible = false
    p.observeField("loadStatus", "onLogoStatus")
    m.logoArt = p
    return p
end function

sub onLogoStatus()
    if m.logoArt = invalid or not m.logoArt.visible or m.logoArt.uri = "" then return
    if m.logoArt.loadStatus <> "failed" then return
    item = m.top.itemContent
    m.logoArt.visible = false
    m.logoArt.uri = ""
    if item = invalid or not m.landscape then return
    titleY = m.logoTitleY
    if titleY = invalid then titleY = m.top.height - 60
    m.cardTitle.text = item.title
    m.cardTitle.translation = [22, titleY]
    m.cardTitle.visible = true
    if m.kicker.visible then m.kicker.translation = [22, titleY - 30]
end sub

sub onLookChange()
    if m.top.itemContent <> invalid then onContent()
end sub

sub noteAct(name as string)
    ' Fase 3A: diagnostico de actividad retirado; sin escrituras a m.global.
end sub

sub onArtStatus()
    noteAct("PosterItem.onArtStatus")
    m.frame.visible = m.art.loadStatus <> "ready"
    if m.art.loadStatus <> "failed" then return
    item = m.top.itemContent
    if item = invalid then return
    if m.backdropMode and m.art.uri <> item.HDPosterUrl and item.HDPosterUrl <> ""
        m.art.uri = item.HDPosterUrl
        return
    end if
    if item.hasField("remote") and item.remote <> "" and Left(m.art.uri, 4) <> "http" and m.art.uri <> item.remote
        m.art.uri = item.remote
        return
    end if
    if m.retried <> true and Left(m.art.uri, 4) = "http"
        m.retried = true
        u = m.art.uri
        m.art.uri = ""
        m.art.uri = u
        return
    end if
    if not item.hasField("fallback") then return
    if item.fallback <> "" and m.art.uri <> item.fallback then m.art.uri = item.fallback
end sub

function fieldOf(item as object, name as string) as string
    if not item.hasField(name) then return ""
    v = item.getField(name)
    if v = invalid or GetInterface(v, "ifString") = invalid then return ""
    return v
end function

sub applyShift()
    noteAct("PosterItem.applyShift")
    shift = m.global.expandShift
    if shift <= 0 and m.shifted <> true then return
    dx = 0
    if shift > 0
        item = m.top.itemContent
        row = m.global.expandRow
        if item <> invalid and row <> invalid
            parent = item.getParent()
            if parent <> invalid and parent.isSameNode(row)
                if itemIndex(item, parent) > m.global.expandIndex then dx = shift
            end if
        end if
    end if
    m.body.translation = [dx, 0]
    m.shifted = dx <> 0
end sub

function itemIndex(item as object, parent as object) as integer
    if item.hasField("idx") then return item.idx
    if m.indexOf <> invalid and m.indexOf.isSameNode(item) then return m.indexCache
    idx = -1
    for i = 0 to parent.getChildCount() - 1
        if parent.getChild(i).isSameNode(item)
            idx = i
            exit for
        end if
    end for
    m.indexOf = item
    m.indexCache = idx
    return idx
end function

sub onContent()
    noteAct("PosterItem.onContent")
    item = m.top.itemContent
    if item = invalid then return
    if m.global.hasField("expandShift") then applyShift()
    if item.hasField("watched") and (m.watchItem = invalid or not item.isSameNode(m.watchItem))
        if m.watchItem <> invalid then m.watchItem.unobserveFieldScoped("watched")
        m.watchItem = item
        item.observeFieldScoped("watched", "onWatched")
    end if
    onWatched()
    m.name.text = item.title
    m.retried = false
    m.backdropMode = Is_Backdrop_Card(item)
    if item.hasField("channelKey") then m.art.loadDisplayMode = "scaleToFit" else m.art.loadDisplayMode = "scaleToZoom"
    m.art.uri = Art_Url(item)
    if m.logoArt <> invalid
        m.logoArt.uri = ""
        m.logoArt.visible = false
    end if
    isFolder = fieldOf(item, "itemType") = "folder"
    m.body.visible = not item.hasField("heroCard")
    Under_Paint()
    Gif_Update(m.ring.visible)
    if fieldOf(item, "itemType") = "seeall"
        m.art.uri = ""
        m.frame.visible = true
        m.cw.visible = false
        m.shade.visible = false
        m.name.visible = true
        m.name.maxLines = 2
        m.name.vertAlign = "center"
        m.name.color = "0xFFFFFFFF"
        m.name.translation = [14, 14]
        m.name.width = m.top.width - 28
        m.name.height = m.top.height - 28
        m.name.text = item.title + "  ›"
    else if isFolder
        hide = item.hasField("hideTitle") and item.hideTitle = true
        m.cw.visible = false
        m.shade.visible = not hide
        m.name.visible = not hide
        m.name.maxLines = 1
        m.name.vertAlign = "bottom"
        m.name.color = "0xFFFFFFFF"
        m.name.translation = [12, m.top.height - 62]
        m.name.height = 50
        m.frame.visible = m.art.loadStatus <> "ready"
    else if m.landscape
        m.name.visible = false
        m.shade.visible = true
        m.cw.visible = true
        layoutCard(item)
    else
        m.name.visible = true
        m.name.maxLines = 5
        m.name.vertAlign = "center"
        m.name.color = "0xC9C9D6FF"
        m.name.translation = [14, 14]
        m.name.height = m.top.height - 28
        m.shade.visible = false
        m.cw.visible = false
    end if
    if item.hasField("channelKey") and m.top.width > 0
        m.art.translation = [40, 16]
        m.art.width = m.top.width - 80
        m.art.height = m.top.height - 78
        m.frame.visible = true
        m.shade.visible = false
        m.name.visible = true
        m.name.color = "0xF2F2F7FF"
        m.name.translation = [14, m.top.height - 58]
        m.name.height = 48
    else if m.top.width > 0
        m.art.translation = [0, 0]
        m.art.width = m.top.width
        m.art.height = m.top.height
    end if
    progress = 0.0
    if item.hasField("progress") then progress = item.progress
    if progress > 0.01
        m.track.visible = true
        m.bar.visible = true
        accent = "0x7C4DFFFF"
        if m.global.hasField("accent") then accent = m.global.accent
        m.bar.color = accent
        if progress > 1 then progress = 1
        m.bar.width = m.track.width * progress
    else
        m.track.visible = false
        m.bar.visible = false
    end if
end sub

sub layoutCard(item as object)
    w = m.top.width
    h = m.top.height
    if w <= 0 or h <= 0 then return
    pad = 22
    badge = fieldOf(item, "badge")
    m.badge.text = badge
    m.badgeBg.visible = badge <> ""
    m.badge.visible = badge <> ""
    if badge <> ""
        m.badge.width = 0
        m.badge.height = 0
        bw = m.badge.boundingRect().width
        if bw <= 0 then bw = Len(badge) * 10
        bw = bw + 30
        if bw > w - 32 then bw = w - 32
        m.badgeBg.width = bw
        m.badgeBg.height = 40
        m.badgeBg.translation = [w - 15 - bw, 15]
        m.badge.width = bw
        m.badge.height = 40
        m.badge.translation = [w - 15 - bw, 15]
    end if
    kicker = fieldOf(item, "kicker")
    subText = fieldOf(item, "subtitle")
    m.kicker.text = kicker
    m.cardSub.text = subText
    m.kicker.visible = kicker <> ""
    m.cardSub.visible = subText <> ""
    textW = w - pad * 2
    m.kicker.width = textW
    m.cardTitle.width = textW
    m.cardSub.width = textW
    y = h - pad
    if subText <> ""
        y = y - 30
        m.cardSub.translation = [pad, y]
    end if
    titleY = y - 38
    m.logoTitleY = titleY
    logo = ""
    if m.backdropMode then logo = fieldOf(item, "logo")
    logoOn = false
    if logo <> ""
        node = Logo_Node()
        if node <> invalid
            logoW = Int(w * 0.65)
            if logoW > textW then logoW = textW
            node.width = logoW
            node.height = 64
            node.loadWidth = logoW
            node.loadHeight = 64
            node.translation = [pad, titleY - 26]
            node.uri = logo
            node.visible = true
            logoOn = true
        end if
    end if
    if logoOn
        m.cardTitle.visible = false
        y = titleY - 26
    else
        if m.logoArt <> invalid
            m.logoArt.uri = ""
            m.logoArt.visible = false
        end if
        m.cardTitle.text = item.title
        m.cardTitle.translation = [pad, titleY]
        m.cardTitle.visible = true
        y = titleY
    end if
    if kicker <> ""
        y = y - 30
        m.kicker.translation = [pad, y]
    end if
end sub

sub onSize()
    noteAct("PosterItem.onSize")
    w = m.top.width
    h = m.top.height
    if w <= 0 or h <= 0 then return
    m.landscape = w > h
    Under_Paint()
    m.frame.width = w
    m.frame.height = h
    Mask_Caps(m.capsHolder, w, h, 22, "0x0C0C0FFF", true)
    m.ring.width = w
    m.ring.height = h
    m.art.width = w
    m.art.height = h
    m.art.loadWidth = w
    m.art.loadHeight = h
    m.shade.width = w
    m.shade.height = h
    m.shade.translation = [0, 0]
    m.name.width = w - 28
    m.name.height = h - 28
    if m.landscape
        m.track.width = w - 40
        m.track.height = 6
        m.track.color = "0x0000004D"
        m.track.translation = [20, h - 14]
        m.bar.height = 6
        m.bar.translation = [20, h - 14]
    else
        m.track.width = w - 24
        m.track.height = 6
        m.track.color = "0xFFFFFF40"
        m.track.translation = [12, h - 14]
        m.bar.height = 6
        m.bar.translation = [12, h - 14]
    end if
    onContent()
end sub

sub paintRing()
    noteAct("PosterItem.paintRing")
    if m.global.hasField("accent")
        m.ring.blendColor = m.global.accent
        m.watchedDot.blendColor = m.global.accent
    end if
end sub

sub Gif_Update(focused as boolean)
    item = m.top.itemContent
    url = ""
    if focused and item <> invalid and not item.hasField("heroCard") then url = fieldOf(item, "gif")
    if url <> "" and LCase(Left(url, 4)) <> "http" then url = ""
    if not m.global.hasField("gifCard") then return
    if m.global.hasField("perfProfile") and m.global.perfProfile = "low" then return
    if url <> ""
        card = m.global.gifCard
        if m.gifSent = url and card <> invalid and card.isSameNode(m.top) and m.global.gifUrl = url then return
        m.gifSent = url
        m.global.gifUrl = url
        m.global.gifCard = m.top
    else if m.gifSent <> invalid
        m.gifSent = invalid
        card = m.global.gifCard
        if card <> invalid and card.isSameNode(m.top)
            m.global.gifUrl = ""
            m.global.gifCard = invalid
        end if
    end if
end sub

sub onWatched()
    noteAct("PosterItem.onWatched")
    item = m.top.itemContent
    show = false
    if item <> invalid and item.hasField("watched") then show = item.watched = true
    m.watched.visible = show and not m.landscape
    m.watched.translation = [m.top.width - 44, 10]
end sub

sub onItemFocus()
    if m.top.focusPercent > 0.001 then m.gotPercent = true
    item = m.top.itemHasFocus
    if m.gotPercent = true then item = m.top.focusPercent > 0.5
    m.ring.visible = item and m.top.rowHasFocus and m.top.rowListHasFocus
    if not m.seenRow and (m.top.rowHasFocus or m.top.rowListHasFocus) then m.seenRow = true
    if not m.seenRow then m.ring.visible = item and Host_Focused()
    focused = m.ring.visible
    Gif_Update(focused and (m.gotPercent <> true or m.top.focusPercent > 0.95))
    if focused = m.reported then return
    m.reported = focused
    noteAct("PosterItem.onItemFocus")
end sub

function Host_Focused() as boolean
    if m.host = invalid
        node = m.top.getParent()
        while node <> invalid
            if node.subtype() = "RowList"
                m.host = node
                exit while
            end if
            node = node.getParent()
        end while
    end if
    if m.host = invalid then return true
    return m.host.isInFocusChain()
end function

sub Under_Paint()
    item = m.top.itemContent
    show = false
    if item <> invalid and not m.landscape
        kind = fieldOf(item, "itemType")
        parent = item.getParent()
        show = kind <> "folder" and kind <> "seeall" and parent <> invalid and parent.hasField("labels") and parent.labels = true
    end if
    m.under.visible = show
    if not show then return
    m.under.text = item.title
    m.under.width = m.top.width
    m.under.translation = [2, m.top.height + 10]
end sub
