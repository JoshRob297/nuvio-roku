' Suite unitaria de components/I18n.brs y components/Config.brs.
sub main()
    ' ---- L: lookup, fallback y cache ----
    m.global = { i18n: { "Hola": "Hello", "   (en curso)": "   (in progress)", "Vacío": "" } }
    m.i18n = invalid
    check("L traduccion", L("Hola"), "Hello")
    check("L conserva espacios en clave", L("   (en curso)"), "   (in progress)")
    check("L valor vacio", L("Vacío"), "")
    check("L clave ausente devuelve texto", L("NoExiste"), "NoExiste")
    check("L texto vacio", L(""), "")

    m.global = { i18n: { "Hola": "New" } }
    check("L cachea tabla hasta invalidar", L("Hola"), "Hello")
    m.i18n = invalid
    check("L recarga al invalidar cache", L("Hola"), "New")

    m.i18n = invalid
    m.global = invalid
    check("L sin global usa texto", L("Hola"), "Hola")
    m.i18n = invalid
    m.global = { i18n: "no-es-AA" }
    check("L i18n no-AA usa texto", L("Hola"), "Hola")
    m.i18n = invalid
    m.global = {}
    check("L global sin i18n usa texto", L("Hola"), "Hola")

    ' ---- Ui_LangCodes / Ui_LangNames ----
    check("ui lang codes", Ui_LangCodes(), ["auto", "es", "en", "pt", "fr", "de", "it", "nl", "pl", "tr", "ro", "cs", "hu"])
    m.global = { i18n: {} }
    m.i18n = invalid
    names = Ui_LangNames()
    check("ui lang names cantidad", names.Count(), 13)
    check("ui lang names auto", names.auto, "Automático")
    check("ui lang names es", names.es, "Español")
    check("ui lang names en", names.en, "English")
    check("ui lang names pt", names.pt, "Português (Brasil)")
    check("ui lang names de", names.de, "Deutsch")
    check("ui lang names hu", names.hu, "Magyar")
    m.global = { i18n: { "Automático": "Auto" } }
    m.i18n = invalid
    check("ui lang names usa traduccion", Ui_LangNames().auto, "Auto")

    ' ---- Ui_LangResolve ----
    m.global = { i18n: {} }
    m.i18n = invalid
    codes = Ui_LangCodes()
    allExplicit = true
    for each c in codes
        if c <> "auto"
            if Ui_LangResolve(c) <> c then allExplicit = false
        end if
    end for
    check("ui lang resolve todos los codigos explicitos", allExplicit, true)
    check("ui lang resolve desconocido cae a en", Ui_LangResolve("zz"), "en")
    check("ui lang resolve auto usa device en", Ui_LangResolve("auto"), "en")

    ' ---- Config ----
    check("config nuvio server", Config_NuvioServer(), "")
    check("config nuvio web", Config_NuvioWeb(), "")
    check("config tmdb key", Config_TmdbKey(), "")
    check("config trakt client id", Config_TraktClientId(), "")
    check("config trakt secret", Config_TraktClientSecret(), "")
    check("config simkl client id", Config_SimklClientId(), "")
    check("config mdb client id", Config_MdbClientId(), "")
    check("config devuelve string", IsStr(Config_NuvioServer()), true)

    finish()
end sub
