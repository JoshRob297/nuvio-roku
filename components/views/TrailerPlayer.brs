sub init()
    L_Texts(["loading"])
    m.video = invalid
    m.loading = m.top.findNode("loading")
end sub

sub Video_Ensure()
    if m.video <> invalid then return
    v = CreateObject("roSGNode", "Video")
    if v = invalid then return
    v.id = "video"
    v.width = 1920
    v.height = 1080
    v.enableUI = true
    m.top.insertChild(v, 1)
    v.observeField("state", "onState")
    m.video = v
end sub

sub Video_Drop()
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

sub onUnmount()
    Video_Drop()
end sub

sub onTrailer()
    t = m.top.trailer
    if t = invalid or Str_Of(t.url) = ""
        if m.video <> invalid then m.video.control = "stop"
        Video_Drop()
        return
    end if
    Video_Ensure()
    if m.video = invalid then return
    content = Trailer_Content(t)
    m.loading.visible = true
    m.video.EnableCookies()
    m.video.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
end sub

sub onState()
    if m.video = invalid then return
    state = m.video.state
    m.loading.visible = state = "buffering" or state = "none"
    if state = "finished" or state = "error"
        m.video.control = "stop"
        m.top.event = { type: "close", error: state = "error" }
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back"
        if m.video <> invalid then m.video.control = "stop"
        m.top.event = { type: "close", error: false }
        return true
    end if
    return false
end function
