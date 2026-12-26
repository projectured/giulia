// The tables of the print of a symbol, as `show` of Julia 1.14 has it, which `test/make-symbol-text.jl` writes. The functions of
// `Print.c` read them. `compiler/CharacterClass.gl` has the same tables.

// For each border, the distance from the border before it, less 1, times the count of the masks, and then the number of the mask from this code point on.
// A digit has 90 values. One from 74 on says that the number goes on.
static const char class_steps[] =
    "#r'#p6dPq\?;#&q\?rR\?#%&+*#&%&*',&#*%'&#%2&q0&qi&qxO&(-6-^;p(p7(4%P%&%.,p1yKA&+-9&#:-*&2&#&p`&v]&|2P~Q&rI&+Ir_-@'s0'#'+'+'2IqF;9q3#-.kBs%phd;.&x8&'N&'"
    "I.-';,fGpE'&q_qF-w\?m#p6fr)_24#.&q4;'_'4'@pSq;2;kBq2&NQ_riq1'r(t(4'pS'Pg+,d&pF2&U-+-pn&N&#49.&'N.+.4#X#;+&5+,f:I2'#.2&G;+-pn&N&+&+&+.#'@<+.25#P9&#Og-5"
    "#n2&]&2&pn&N&+&@.&'U'2'2-#p>.+,d&#P'G'2&U-+-pn&N&+&@.&'N.+.2C@;+&5+,f,Gg&#&G42&94+&#&+4+424p'<@52'9-#J#p6p0UCBU&2&q*&pC.&'N'2'9Q+&2&+-.+,dVP.2&U&2&q*&"
    "d&@.&'N'2'9Q+B2&.+,d&.#p*;]&2&rb-'N'2';+;5%P5+,pZN'2&pQ4q1&]&#-N5#<G'#'UHd.+p0sH&.N;XU%drR+&#&@&q1&#&g&._#-@&#'N%d-9ql9p>#&5-Hpb'&'&'#<-U&r;<p`'-Ck'r;"
    "&X&G&+B9rRs%pb%dIJ;<4'4.P5;p1p)'%g;rW&#B#-rm&p~B&9-N&#&9-r_&9-r&&9-N&#&9-p<&t:&9-u6.2^p`4q\?Iw'-G4ryT&pJ&q\?Bv#4kPpT9_p[2mpT+p)p.&2'+p)seqj4#4.#,dHdpM"
    "2'%dIw<PC-r0&#BuKfqc'p'<p';#Afq[-@ms);q\?Hk4t=@;sld'qT.%dHdp0#Xu(p\?BsApLU3dPg_]54q_p0,fs,p5p)r>p`Vd43fr;-kBrm-2pF2'pi<&J&.4#Bs-&(&(-(W(&(I(&(4(&(&(-("
    "&64/&(p7sP&6&=-=&=&(&D&/&6'tnpy3-G-rI-G-U&#&#&#&qc-si&O&%42&O49-G%4p/2-2&O+rU#nGO+pY#.#E#pT(#.KJhB(pErBnr&p>v*&:pEr`&+\?@F@*#*2*#19*#T+191+1#*+*#*G*#*"
    "#F91#*#pPp)#&MI\?21P@*P]8+*+*-*pe1t%*pC*I+8#1#*#*U84M9*k*q=\?p7U;p`-N-pf&tO&q[q:rWIuYq%kphtQv:q%pp:&]&qvbp6q^s=#\?2T+14+q)+82*Ppw3q8\?9r:s0M#1#qlq\?1+"
    "8#*9qi#*2p;#*+1+;T-p5;1#*#1p.*p51G\?p<*d1+1i*xF*#p;+p&9BsKpi1IrP-pw[-yS4+^#-rI&#B#-t3P#p\?&q*_N&N&N&N&N&N&N&N'qjs@#ql+s9q\?&w<p)ps/qApC;9f+p)gG&p'&+&w"
    "'.-@&wC&9Brm&w`&,;vG_sE%fq]W%p>qkfrQp>y{rZ4t,_s7-px>4pDf+pbsA9'd&qf-vJ+p6q,=4,-xU-v];#p7pM&5&<&q-B<#3I9Isbp*-sVpQedJpSG4#&.%fqPU-q-p.p)qT5;sAp5p7%dIC&"
    "ef@&rbp5_5&X+,dIqI4sV&'4.-C-'&#q32-n@-5+fG-G-G_N&N&rn&p6-+-ybU'+,dIsqoYp)q*;sLrp~EqqK-xjrKNp)@B'&d&p.&@&#&+&+&y.pLqr]-|KqlpFpCpFpC3+q22q:#I@&{VP#ldPq"
    "\?34q\?mw<4G-G-G-24+%&2&*;+pLp'&q\?&pX&+&p<-p5r/zLp(s04t_;pK-2&p.4#s@s3#{5qT4sLp\?%qF;qk9_q[BrL@Bq[-r;;U&@rh}d,dIr;;r;;rWWsbp)k&p<&N&+&k&p<&N&+4sbp)p|"
    "<_pnfUq3G&rf&p5tnG-#&s)&+4#-q*,Wq9PqcV]sGpX&+ABq#G;q\?Iq\?rKt3:-,pC,s9'2'+C;9&2&qT.2<%]q,qU+&qU2qlrE+:@pEt%fpn,WpXAWpQq+NvIuat.sZp0sZOIr>9VdHfqM5@&q*p"
    "sLqc&rf'+4+pEG%.@&q['pEqUf#Wq&l9qHpT9rhphNpbq*`4slp<lq_&.-#`;s3kQ#p0q8OdJ4r>p5%d;'-#Wr7#-#`4sHp79<9',f#&#:p`mpQ&q;p'J&.#t`N&#&9&p<&dPsAp'AdJ9&U-+-pn&N"
    "&+&@'-'N.+.2-#J#BC+.N5@md&#-#&rI&']'#.#'9'B'&#p1+qVslpS9Ad<&2q^sHpb+&#Vd~SsAN.]q,<+r/sHpJ4#ldrKs%p0#OdHp`qOqF.p<:p'4UppDs,p<xHtmpXp)U-#-U&+&q4G'+.;'&'"
    "+p(duMU-rSN.P#&'#qH'frZP'9X#W'ms:pC4#pSuapL#vnUw7r&p=dI]&rEU'W#p=qTBq[.pn'p5ucN&+&rLG5#'+'P'#VdIG&+&qm@'+'B#OdIs):dJ&#puEp[9`-'&p.&r0N5@p/g#vm#p=piqTp"
    "7tv-xOyIBprHp)p|<|yZx*p>ut;pF&Jp<fpvxaBrv(qwv(q_pRdyrlrtZPqc%dIv@%dIq[.@msHNBU&#ed%N&pgBpXqw`s03dpqUtmq*_q8-q8s+v#<&'t,Q;p.tn+&'#n-@_qzyVr=r-wiy_p0tu"
    "\?p7sZq|x09&N&+&p{#_#qV2-#p7@Pqt\?|y7y&Bp.4]Pd-'+pvs>puRf24qx/Iq*&2mpCpFs7.q*_yftQpv1frS-tRB5GXW.Pq_;|k4#g4X-.&qm+t_p`p(p`p)w.^q8{Xvk&uR&+-#-+-9&p'&#&"
    "N&u(&9-U&N&qM&9&@&#4N&qo0&pzK-paq^ro@t.<sUX&p8&+pc@'p<uw\?{3p7Nt'6&sAN'pJ.N'+'@Bt^r)#yKs05PN,d;+p}3q_#pLs,:dB#qzbqP:dps1q_-%dpqNqc&5&.&Q-C#W+pt-N&9&+&"
    "p<&pqL,`Nrau@P#:dsy[tJ%4%9v,s2%p<pq99&qF&+&#-#&d&9&#&#I#;#&#&#&2&+&#-#&#&#&#&#&+&#-9&N&9&9&#&d&pJB2&@&pJp}Os);x\?p)p<-p<&p<&rBep0~5t.qTp0s);]P+p7G}Ipv"
    "UBssl-pJ4p.4psY;p';qM;t3WdIrWWq[-p';+t`qoEWp5-p.4uR&#4pQ&p.4p'B|a&wRf#up8~{wnqlpx}J&qqq+-q{qap>ry[}x3rr1w}Ap|r,Brqr%}zu-sq~G~qx{HpuQ";
// For each border with the number 1, 65, 129, …: 4 digits with its code point times the count of the masks, and the number of the mask. Then 2 digits with
// the place behind this border in `class_steps`.
static const char class_starts[] =
    "#####&##jT#t#%Ty%f#&1*&]#&AO'C#&TD(,#&ip(r#''N)^#'D}*J#()u+<#)=8,7#*){-/#*PU-|#+.5.l#+P,/Z#+uw0L#-@G1K#./X2A#HQ43D#INN4A#J&P53#]Q>67#^K<76#_RR82#`Cr90"
    "#aBz:0#aqh;%#b8g;o#c\?P<n#d-Z=h#i8.>l#vHY\?t%0{yA*%1oeA{%5QKC)%7C:C}%83|Dr%pM-F)";
// The masks, each one as the byte after `0` with its number: 1 starts a name, 2 is in a name, 4 follows an operator, 8 is an operator, 16 takes a suffix.
static const char class_masks[] =
    "023678H";
// The operators with a sign of ASCII, one in each line. A `+` behind one says that it takes a suffix, and a `-` that it takes none.
static const char sign_operators[] =
    "\n!+\n!=+\n!==+\n$-\n$=-\n%+\n%=-\n&+\n&&-\n&=-\n'-\n*+\n*%+\n*%=-\n*=-\n++\n+%+\n+%=-\n+++\n+=-\n-+\n-%+\n-%=-\n-->+\n-=-\n->-\n.-\n..-\n...-\n.<:+\n"
    ".>:+\n/+\n//+\n//=-\n/=-\n:-\n::-\n:=-\n<+\n<--+\n<-->+\n<:-\n<<+\n<<=-\n<=+\n<|+\n=-\n==+\n===+\n=>+\n>+\n>:-\n>=+\n>>+\n>>=-\n>>>+\n>>>=-\n\?-\n\\+"
    "\n\\=-\n^+\n^=-\n|+\n|=-\n|>+\n||-\n~-\n÷=-\n−%=-\n⊻=-\n";
// The operators that take no dot before them.
static const char dotless_operators[] =
    "\n$\n$=\n->\n:\n::\n:=\n\?\n";
