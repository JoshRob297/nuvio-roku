' Utilidades minimas de asercion para suites brs-node.
sub check(name as string, value as dynamic, expected as dynamic)
    if FormatJson(value) = FormatJson(expected) then
        print "ok "; name
    else
        print "FALHOU "; name; ": "; FormatJson(value); " esperado "; FormatJson(expected)
    end if
end sub

sub contains(name as string, text as string, needle as string)
    if Instr(1, text, needle) > 0 then
        print "ok "; name
    else
        print "FALHOU "; name; ": "; text; " no contiene "; needle
    end if
end sub

sub finish()
    print "fim"
end sub
