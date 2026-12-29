' Mocks para aislar red, registro y preferencias en las suites unitarias.
' Solo se cargan en suites que no incluyen Store.brs (evita choque de nombres).

sub mockReset()
    m.testPrefs = { audioSafe: true, stereoOnly: false, rokuSafe: true }
    m.httpCalls = []
    m.httpResponses = []
    m.httpIndex = 0
    m.httpDefault = invalid
    m.fetchCalls = []
    m.fetchResult = invalid
    m.addons = []
    m.integrations = {}
    m.savedIntegrations = 0
end sub

function St_Pref(name as string) as dynamic
    if type(m.testPrefs) = "roAssociativeArray" and m.testPrefs.DoesExist(name) then return m.testPrefs[name]
    return invalid
end function

function St_AddAddon(raw as dynamic) as boolean
    if type(m.addons) <> "roArray" then m.addons = []
    m.addons.Push(raw)
    return true
end function

function Http_FetchJson(url as string, timeout as integer) as dynamic
    if type(m.fetchCalls) <> "roArray" then m.fetchCalls = []
    m.fetchCalls.Push({ url: url, timeout: timeout })
    return m.fetchResult
end function

function Http_Request(method as string, url as string, headers as dynamic, body as dynamic, timeout as integer) as object
    if type(m.httpCalls) <> "roArray" then m.httpCalls = []
    m.httpCalls.Push({ method: method, url: url, headers: headers, body: body, timeout: timeout })
    if type(m.httpResponses) = "roArray" and m.httpIndex < m.httpResponses.Count()
        reply = m.httpResponses[m.httpIndex]
        m.httpIndex = m.httpIndex + 1
        return reply
    end if
    if m.httpDefault <> invalid then return m.httpDefault
    return { code: 0, body: "", json: invalid }
end function

function St_Integrations() as object
    if type(m.integrations) <> "roAssociativeArray" then m.integrations = {}
    return m.integrations
end function

sub St_SaveIntegrations(s as object)
    m.integrations = s
    m.savedIntegrations = m.savedIntegrations + 1
end sub
