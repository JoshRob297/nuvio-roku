sub init()
    m.backdrop = m.top.findNode("backdrop")
    m.solid = m.top.findNode("solid")
    m.fadeLeft = m.top.findNode("fadeLeft")
    m.fadeBottom = m.top.findNode("fadeBottom")
    m.floor = m.top.findNode("floor")
    m.logo = m.top.findNode("logo")
    m.title = m.top.findNode("title")
    m.imdb = m.top.findNode("imdb")
    m.metaRow = m.top.findNode("metaRow")
    m.rating = m.top.findNode("rating")
    m.metaLine = m.top.findNode("metaLine")
    m.description = m.top.findNode("description")
    m.ratingsRow = m.top.findNode("ratingsRow")
    m.dotRow = m.top.findNode("dotRow")
    m.solidOn = true
    m.floorOn = true
    m.descBase = { y: 392, lines: 3, height: 130 }
    m.video = invalid
    m.title.font.size = 64
    m.logo.observeField("loadStatus", "onLogoStatus")
    m.artUi = Art_UiName()
    m.artProf = ""
    artDims = Art_HeroDims(Art_ProfileOf(m.global), m.artUi)
    Art_ClampNode(m.backdrop, artDims.w, artDims.h)
    m.bgNext = m.top.createChild("Poster")
    m.bgNext.width = 1
    m.bgNext.height = 1
    m.bgNext.opacity = 0.01
    Art_ClampNode(m.bgNext, artDims.w, artDims.h)
    m.bgNext.observeField("loadStatus", "onBgNext")
    m.bgWant = ""
    m.bgWait = m.top.createChild("Timer")
    m.bgWait.duration = 0.7
    m.bgWait.repeat = false
    m.bgWait.observeField("fire", "onBgWait")
    m.local = {}
    m.pending = {}
    m.cacheJobs = []
    m.lastLogo = ""
    m.boxTop = 120
    m.boxHeight = 180
    m.full = false
end sub

sub layout()
    if m.top.fullscreen
        m.backdrop.translation = [0, 0]
        m.backdrop.width = 1920
        m.backdrop.height = 1080
        m.solid.visible = false
        m.fadeLeft.translation = [0, 0]
        m.fadeLeft.width = 1400
        m.fadeLeft.height = 1080
        m.fadeBottom.translation = [0, 600]
        m.fadeBottom.height = 480
        m.floor.visible = false
        m.boxTop = 200
        m.boxHeight = 200
        m.logo.translation = [160, 200]
        m.logo.height = 200
        m.title.translation = [160, 250]
        m.top.findNode("metaRow").translation = [160, 440]
        m.description.translation = [160, 504]
        m.description.maxLines = 4
        m.description.height = 170
        m.descBase = { y: 504, lines: 4, height: 170 }
        Hero_Ratings(m.lastRatings)
        return
    end if
    m.fadeBottom.height = 346
    m.boxTop = 120
    m.boxHeight = 180
    m.title.translation = [160, 150]
    m.title.height = 150
    m.metaRow.translation = [160, 330]
    m.descBase = { y: 392, lines: 3, height: 130 }
    m.backdrop.opacity = 1
    m.solidOn = true
    m.floorOn = true
    if m.top.bare
        m.backdrop.translation = [700, 0]
        m.backdrop.width = 1220
        m.backdrop.height = 686
        m.backdrop.opacity = 0.55
        m.fadeLeft.translation = [700, 0]
        m.fadeLeft.width = 900
        m.fadeLeft.height = 686
        m.fadeBottom.translation = [0, 380]
        m.fadeBottom.height = 306
        m.floor.translation = [0, 684]
        m.floor.height = 396
        m.solidOn = false
    else if m.top.wide
        m.backdrop.translation = [0, 0]
        m.backdrop.width = 1920
        m.backdrop.height = 1080
        m.fadeLeft.translation = [0, 0]
        m.fadeLeft.width = 1300
        m.fadeLeft.height = 1080
        m.fadeBottom.translation = [0, 560]
        m.fadeBottom.height = 520
        m.solidOn = false
        m.floorOn = false
    else
        m.backdrop.translation = [560, 0]
        m.backdrop.width = 1360
        m.backdrop.height = 765
        m.fadeLeft.translation = [560, 0]
        m.fadeLeft.width = 760
        m.fadeLeft.height = 765
        m.fadeBottom.translation = [0, 420]
        m.floor.translation = [0, 764]
        m.floor.height = 316
    end if
    m.solid.visible = m.solidOn and not m.top.immersive
    m.floor.visible = m.floorOn and not m.top.immersive
    text = 1.0
    if m.top.bare then text = 0.0
    for each node in [m.logo, m.title, m.metaRow, m.description, m.ratingsRow, m.dotRow]
        node.opacity = text
    end for
    m.logo.translation = [160, m.boxTop]
    m.logo.height = m.boxHeight
    Hero_VideoBox()
    Hero_Ratings(m.lastRatings)
    onLogoStatus()
end sub

sub Hero_Ratings(list as dynamic)
    m.lastRatings = list
    m.ratingsRow.removeChildrenIndex(m.ratingsRow.getChildCount(), 0)
    base = m.descBase
    hasImdb = false
    if type(list) = "roArray" and list.Count() > 0
        for each r in list
            pair = m.ratingsRow.createChild("LayoutGroup")
            pair.layoutDirection = "horiz"
            pair.itemSpacings = [10]
            pair.vertAlignment = "center"
            icon = pair.createChild("Poster")
            icon.uri = textOf(r.icon)
            icon.loadDisplayMode = "scaleToFit"
            if textOf(r.source) = "imdb"
                hasImdb = true
                icon.width = 72
                icon.height = 36
            else
                icon.width = 28
                icon.height = 28
            end if
            value = pair.createChild("Label")
            value.font = "font:SmallSystemFont"
            value.color = "0xC9C9D4FF"
            value.text = textOf(r.value)
        end for
        m.ratingsRow.visible = true
        m.ratingsRow.translation = [160, base.y]
        m.description.translation = [160, base.y + 58]
        m.description.maxLines = base.lines - 1
        m.description.height = base.height - 40
    else
        m.ratingsRow.visible = false
        m.description.translation = [160, base.y]
        m.description.maxLines = base.lines
        m.description.height = base.height
    end if
    m.hideImdb = hasImdb
end sub

sub render()
    d = m.top.data
    if d = invalid then return
    prof = Art_ProfileOf(m.global)
    if prof <> m.artProf
        artDims = Art_HeroDims(prof, m.artUi)
        Art_ClampNode(m.backdrop, artDims.w, artDims.h)
        Art_ClampNode(m.bgNext, artDims.w, artDims.h)
        m.artProf = prof
    end if
    m.title.text = textOf(d.title)
    m.logoRemote = Img_Sized(textOf(d.logo), Art_ImageSize("logo", prof))
    logo = localOf(m.logoRemote)
    if d.logoPending = true then logo = ""
    if logo <> m.lastLogo
        m.lastLogo = logo
        m.logo.visible = false
        m.title.visible = true
        if logo <> ""
            m.logo.width = 620
            m.logo.height = m.boxHeight
            m.logo.uri = logo
        else
            m.logo.uri = ""
        end if
    end if
    Hero_Ratings(d.ratings)
    rating = textOf(d.rating)
    if m.hideImdb then rating = ""
    m.imdb.visible = rating <> ""
    m.rating.visible = rating <> ""
    if rating <> ""
        m.metaRow.itemSpacings = [14]
        m.imdb.width = 84
    else
        m.metaRow.itemSpacings = [0]
        m.imdb.width = 0
    end if
    m.rating.text = rating
    m.metaLine.text = textOf(d.metaLine)
    m.description.text = textOf(d.description)
    m.bgRemote = Img_Sized(textOf(d.background), Art_ImageSize("background", prof))
    bg = localOf(m.bgRemote)
    if bg = m.backdrop.uri then
        m.bgWant = ""
    else if bg = ""
        m.bgWant = ""
        m.backdrop.uri = ""
    else if bg <> m.bgWant
        m.bgWant = bg
        if m.backdrop.uri = "" then m.backdrop.uri = bg
        if m.bgNext.uri = bg and m.bgNext.loadStatus = "ready"
            m.backdrop.uri = bg
            m.bgWant = ""
            return
        end if
        m.bgNext.uri = bg
        m.bgWait.control = "stop"
        m.bgWait.control = "start"
    end if
end sub

sub onBgWait()
    if m.bgWant = "" then return
    m.backdrop.uri = m.bgWant
    m.bgWant = ""
end sub

sub onPreload()
    list = m.top.preload
    if type(list) <> "roArray" then return
    urls = []
    prof = Art_ProfileOf(m.global)
    for each entry in list
        url = textOf(entry.url)
        if url <> ""
            if entry.kind = "logo" then url = Img_Sized(url, Art_ImageSize("logo", prof)) else url = Img_Sized(url, Art_ImageSize("background", prof))
            if Left(url, 4) = "http" and not m.local.DoesExist(url) and not m.pending.DoesExist(url) and urls.Count() < 10
                m.pending[url] = true
                urls.Push(url)
            end if
        end if
    end for
    if urls.Count() = 0 then return
    light = Perf_Light()
    maxJobs = 2
    if light then maxJobs = 1
    while m.cacheJobs.Count() >= maxJobs
        old = m.cacheJobs.Shift()
        old.cancel = true
    end while
    task = CreateObject("roSGNode", "PosterCacheTask")
    task.quick = true
    if light then task.slots = 1 else task.slots = 2
    task.urls = urls
    task.observeField("result", "onCacheDone")
    task.control = "RUN"
    m.cacheJobs.Push(task)
end sub

sub onCacheDone(event as object)
    task = event.getRoSGNode()
    for i = 0 to m.cacheJobs.Count() - 1
        if m.cacheJobs[i].isSameNode(task)
            m.cacheJobs.Delete(i)
            exit for
        end if
    end for
    for each url in task.urls
        m.pending.Delete(url)
    end for
    found = task.result
    if type(found) <> "roAssociativeArray" then return
    for each k in found
        m.local[k] = found[k]
    end for
    if m.local.Count() > 400 then m.local = found
end sub

function Hero_Local(url as dynamic) as string
    u = Str_Of(url)
    if u <> "" and m.local.DoesExist(u) then return m.local[u]
    return ""
end function

function localOf(url as string) as string
    if url <> "" and m.local.DoesExist(url) then return m.local[url]
    return url
end function

sub onBgNext()
    status = m.bgNext.loadStatus
    if m.bgWant = "" or m.bgNext.uri <> m.bgWant then return
    if status = "failed" and Left(m.bgWant, 4) <> "http" and Left(Str_Of(m.bgRemote), 4) = "http"
        m.local.Delete(m.bgRemote)
        m.bgWant = m.bgRemote
        m.bgNext.uri = m.bgRemote
        return
    end if
    if status = "ready" or status = "failed"
        m.bgWait.control = "stop"
        m.backdrop.uri = m.bgWant
        m.bgWant = ""
    end if
end sub

sub onLogoStatus()
    status = m.logo.loadStatus
    if status = "ready" and m.logo.uri <> ""
        bw = m.logo.bitmapWidth
        bh = m.logo.bitmapHeight
        if bw > 0 and bh > 0
            maxH = m.boxHeight
            if bw < bh * 1.6 then maxH = Int(m.boxHeight * 1.35)
            scale = 620 / bw
            if bh * scale > maxH then scale = maxH / bh
            m.logo.width = Int(bw * scale)
            m.logo.height = Int(bh * scale)
            m.logo.translation = [160, m.boxTop + m.boxHeight - m.logo.height]
        end if
        m.logo.visible = true
        m.title.visible = false
    else if status = "failed"
        if m.logo.uri <> "" and Left(m.logo.uri, 4) <> "http" and Left(Str_Of(m.logoRemote), 4) = "http"
            m.local.Delete(m.logoRemote)
            m.lastLogo = m.logoRemote
            m.logo.uri = m.logoRemote
            return
        end if
        m.logo.visible = false
        m.title.visible = true
    end if
end sub

function textOf(v as dynamic) as string
    if v = invalid then return ""
    if GetInterface(v, "ifString") <> invalid then return v
    return ""
end function

sub Hero_VideoEnsure()
    if m.video <> invalid then return
    v = CreateObject("roSGNode", "Video")
    if v = invalid then return
    v.id = "video"
    v.translation = m.backdrop.translation
    v.width = m.backdrop.width
    v.height = m.backdrop.height
    v.enableUI = false
    v.focusable = false
    v.visible = false
    m.top.insertChild(v, 1)
    v.observeField("state", "onVideoState")
    m.video = v
end sub

sub Hero_VideoDrop()
    v = m.video
    m.video = invalid
    if v = invalid then return
    try
        v.unobserveField("state")
        v.control = "stop"
        v.content = invalid
        p = v.getParent()
        if p <> invalid then p.removeChild(v)
    catch e
    end try
end sub

sub Hero_VideoStop()
    m.wantVideo = false
    if m.video <> invalid
        m.video.control = "stop"
        m.video.visible = false
    end if
    Hero_VideoDrop()
end sub

sub Hero_Release()
    Hero_VideoStop()
    if m.bgWait <> invalid then m.bgWait.control = "stop"
    if m.bgNext <> invalid then m.bgNext.uri = ""
    if m.backdrop <> invalid then m.backdrop.uri = ""
    if m.logo <> invalid then m.logo.uri = ""
    m.bgWant = ""
    m.bgRemote = ""
    m.lastLogo = ""
    m.logoRemote = ""
    m.local = {}
    m.pending = {}
    if type(m.cacheJobs) = "roArray"
        for each t in m.cacheJobs
            if t <> invalid
                try
                    t.unobserveField("result")
                    t.cancel = true
                catch e
                end try
            end if
        end for
        m.cacheJobs = []
    end if
end sub

sub onUnmount()
    Hero_VideoDrop()
    if m.bgWait <> invalid
        m.bgWait.control = "stop"
        m.bgWait.unobserveField("fire")
    end if
    if m.bgNext <> invalid then m.bgNext.unobserveField("loadStatus")
    if m.logo <> invalid then m.logo.unobserveField("loadStatus")
    if type(m.cacheJobs) = "roArray"
        for each t in m.cacheJobs
            if t <> invalid
                t.unobserveField("result")
                t.cancel = true
            end if
        end for
        m.cacheJobs = []
    end if
end sub

sub onTrailer()
    t = m.top.trailer
    if t = invalid or Str_Of(t.url) = ""
        Hero_VideoStop()
        m.backdrop.visible = not m.top.videoMode
        Hero_Immersive(false)
        return
    end if
    m.wantVideo = true
    m.full = Bool_Of(t.full, false)
    Hero_VideoEnsure()
    if m.video = invalid then return
    Hero_VideoBox()
    m.video.mute = m.top.muted
    m.video.content = Trailer_Content(t)
    m.video.control = "play"
end sub

sub onVideoState()
    if m.video = invalid then return
    state = m.video.state
    if state = "playing" and not Bool_Of(m.wantVideo, false)
        Hero_VideoStop()
        return
    end if
    if state = "playing"
        m.video.visible = true
        m.backdrop.visible = false
        if m.full then Hero_Immersive(true)
    else if state = "finished" or state = "error" or state = "stopped"
        Hero_VideoDrop()
        m.backdrop.visible = not m.top.videoMode
        Hero_Immersive(false)
    end if
end sub

sub Hero_VideoBox()
    if m.video = invalid then return
    m.video.translation = m.backdrop.translation
    m.video.width = m.backdrop.width
    m.video.height = m.backdrop.height
end sub

sub Hero_Immersive(on as boolean)
    if on = m.top.immersive then return
    if on
        if m.video <> invalid
            m.video.translation = [0, 0]
            m.video.width = 1920
            m.video.height = 1080
        end if
    else
        Hero_VideoBox()
    end if
    m.solid.visible = not on and not m.top.fullscreen and m.solidOn
    m.floor.visible = not on and not m.top.fullscreen and m.floorOn
    m.fadeLeft.visible = not on
    m.fadeBottom.visible = not on
    m.metaRow.visible = not on
    m.description.visible = not on
    m.ratingsRow.visible = not on and m.ratingsRow.getChildCount() > 0
    m.top.immersive = on
end sub

sub onVideoMode()
    m.backdrop.visible = not m.top.videoMode
end sub

sub onDots()
    d = m.top.dots
    count = 0
    index = 0
    if type(d) = "roAssociativeArray"
        if d.count <> invalid then count = d.count
        if d.index <> invalid then index = d.index
    end if
    if count < 2 then count = 0
    while m.dotRow.getChildCount() > count
        m.dotRow.removeChildIndex(m.dotRow.getChildCount() - 1)
    end while
    while m.dotRow.getChildCount() < count
        dot = m.dotRow.createChild("Poster")
        dot.uri = "pkg:/images/c/d20.png"
        dot.width = 12
        dot.height = 12
    end while
    for i = 0 to count - 1
        dot = m.dotRow.getChild(i)
        if i = index then dot.blendColor = "0xFFFFFFFF" else dot.blendColor = "0xFFFFFF59"
    end for
end sub
