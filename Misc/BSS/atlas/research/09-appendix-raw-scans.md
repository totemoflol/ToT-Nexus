# 9. Appendix: raw analysis scans

Verbatim scanner outputs from the Phase 2 analysis session (three passes,
re-run against the capture set). These are the primary evidence behind
docs 01-08; each measurement cited with `[VERIFIED]` traces to a line
below. Hashes in pass A are 16-hex prefixes of the SHA-256 register in
[01-restoration-chain.md](01-restoration-chain.md) §1.3.

## pass A - Inventory, VM source anatomy, wrapper probes, executor API scan, clean-source identity, buffer analysis

Source: `phase2-analysis.txt`

````text
=== 1. INVENTORY (size / sha256-16) ===
  VM          232792  1a013cb2f740d0fa
  BUF        1859437  d0d5ef978112ed5a
  B64        2479252  31927b869ce5bc07
  OBF        2414879  b51caf53b5172140
  CLEAN      2299654  f6f7802a6094d2f9
  HIVE         78408  d155b80a2f88e4d3
  WRAP          2881  fc1beed2591abe7b
  README        1364  79eecf756985928e
  loader        4830  0be6e0faac3cbfb5
  devcopy       4830  0be6e0faac3cbfb5
  loader == devcopy: True
  remote OBF       2414879  b51caf53b5172140
  remote README       1364  79eecf756985928e

=== 2. VM SOURCE ANATOMY ===
  capture header: 146 bytes: '-- Recovered from runtime-intercepted loadstring()\n-- source: /home/ubuntu/luraph-atlas-tests/atlas.lua | chunk: 232646_95513527 | bytes: 232646'
  source size: 232646; starts: b'return setmetatable({[4]=buffer.copy,[13454]=function(E,s,s,s,s)return function(s,s,s)local M=s[1];local Q=s[2];return f'
  source tail 420: b');Y=0;end;end;end;end;end,[24]=string.match,[103]=string.unpack,vx=function(E,s,M,Q,Y,p,h)if h<=72 then local T,k,P,P,J=1+Y,(p+101)%256,0,E[16],E.pl;local Y=E[31](M,0+T);P(J,0,(E[27](1701143909,E.El[k],Y)));Y=E.bl[k];return 130,E[114](E.pl,Q),M,s;elseif h<=73 then local Y=E[19](M,1+p);if Y<128 then return 31,p,Y,s;else return 82,p,M,Y;end;else local M=E[19](s,Q+1);return M<128 and 211 or 4,p,M,s;end;end},{}):ul(...);'
  [N]=function entries: 181  (min 1, max 16326)
  identifier-valued entries: 594:
      [4] = buffer.copy
      [13454] = function
      [12797] = function
      [3] = P
      [13706] = function
      [27] = bit32.bxor
      [13167] = function
      [8190] = function
      [12] = function
      [6131] = function
      [17] = function
      [14271] = function
      [7141] = function
      [1033] = function
      [5329] = function
      [50] = buffer.writei16
      [52] = coroutine.close
      [59] = buffer.fromstring
      [91] = function
      [115] = function
      [5] = s
      [4768] = function
      [2] = P
      [15061] = function
      [11413] = function
      [108] = function
      [124] = assert
      [927] = function
      [1026] = function
      [96] = function
      [75] = UDim2.new
      [308] = function
      [5396] = function
      [4] = R
      [2] = h
      [79] = function
      [39] = bit32.lrotate
      [32] = buffer.create
      [14006] = function
      [9483] = function
  string-literal entries: 0
  '__call' occurrences in src: 0
  'setmetatable' occurrences in src: 2
  total 'function' tokens: 772

=== 3. ORIGINAL OBFUSCATED WRAPPER ===
  OBF head 260: b'-- Credits:\n-- Made by chris12089\n-- UI Library based on Elerium and Icons from Lucide\n-- This file was protected using Luraph Obfuscator [https://lura.ph/]\nif _G.loading then return end _G.loading = true if not getthreadidentity or getthreadidentity()<8 then '
  OBF tail 700: b'*9^IOT+oRMWFnf+<j6KPXc.rWQcMNw0BkuHcJwsu{hfc0uQC-tYBOiU+M/Sg]jxY-/cvW^bwWs;FX61lap]i,zb*A9dyg`Pe]j8Q4q^8DF<hD+T`S`q)hcqt8{)yZ{Xr4FszAM(5vv-bVglJQbI^VA`ZK8k>5`G+\\qi@ejXyT97vz7T4?yT,4Y2ZB(bcBn<L6Ra@NftvL19LwPNi\\iCx2>(rzs8dG\\Dr/ohDxGDqa5;jyz`+2,*eSHH2gHpiA/G<R,2)A`TAkS7aOpSNdB9@j4_e1sl0<vY/1LzndfVtNZ8.BXM7:0FQvH;([?l,Y(+@l_a8bt4RDD[XcYM4i5jTDt{aC,1w<UTU27h,cRvleb8;YN9J9l[Vjoe{>]JESMhfx5WFq\'c*hj]==],[100]=buffer.writeu32,[29]=pcall,x={["\\""]="kOKnF",["|"]="b2Wg(",["}"]="M/gpx",["%"]="5l7;N",["#"]="It{iJ",["~"]="tk@M0",[" "]="2{\\\\MR",["$"]="DMz1x",["!"]=":r.\'S",["&"]="D9cHl"},[89]=buffer.readu32,[54]=buffer.tostring,[88]=loadstring,[122]=buffer.readu8,[71]=table.move,[8]=table.pack},{}):j()(...);'
  probe if _G.loading then return end       in OBF: True
  probe j=function(r)                       in OBF: True
  probe 232646                              in OBF: True
  probe 1859437                             in OBF: True
  probe Luraph Decompression Error          in OBF: True
  probe getthreadidentity                   in OBF: True
  probe return setmetatable                 in OBF: True
  wrapper-code-part is excerpt of OBF (code portion found): True

=== 4. EXECUTOR API SCAN (count in VM src / CLEAN / BUF bytes) ===
  API                       VMsrc  CLEAN    BUF
  getthreadidentity             3      2      0
  setthreadidentity             5      4      0
  http_request                  2      2      0
  identifyexecutor              2      4      0
  hookfunction                 19     19      0
  getconnections                2      2      0
  firesignal                    2      2      0
  fireclickdetector             1      1      0
  setclipboard                  4      4      0
  writefile                     4      8      0
  readfile                      4      1      0
  isfile                        4      4      0
  isfolder                      1      0      0
  listfiles                     1      0      0
  makefolder                    1      0      0
  delfile                       1      1      0
  cloneref                      1      2      0
  gethui                        1      0      0
  gethui                        1      0      0
  newcclosure                   5      4      0
  iscclosure                    1      0      0
  loadstring                    3      1      0
  request                       7     16      0
  HttpGet                       0     32      0
  rejoin                        0      2      0
  debug                         4      2      0

=== 5. CLEAN SOURCE (original-main.lua.txt) IDENTITY ===
  chris12089     count: 2
  Elerium        count: 0
  Lucide         count: 0
  [Aa]tlas       count: 31
  Made by        count: 0
  Bee Swarm      count: 0
  Luraph         count: 0
  context chris12089: b'    if v4424 then\n                v4423 = _G.weburl .. "/" .. v4421 or "https://chris12089.github.io/atlas/" .. v4421\n            else\n                v4423 = "https://chris12089.github.io/atlas/" .. '
  lines: 79; 'function' tokens: 1580
  'pcall(' count: 36; ':Connect(' count: 28
  'Instance.new(' count: 22
  'task.spawn' 2, 'task.wait' 244, 'task.delay' 7
  GetService usage: 
  ':FireServer(' count: 0; ':InvokeServer(' count: 0
  '_G.loading' in CLEAN: -1
  identifyexecutor ctx: b'        CoreStats = CoreStats.graphurl\n\n            if CoreStats ~= "" then\n                v5020 = identifyexecutor\n\n                if v5020 then\n                    return v4997.L204_680()\n                end\n\n                return v4997.L204_520()\n            end\n        end\n\n        return v49'
  http_request ctx: b'.)\n    local v4417\n    local v4418\n    v4417, v4418 = ...\n    local v4419 = pcall\n    local v4420 = http_request\n    v4419, v4420 = v4419(v4420, v4417)\n\n    if not (u2 + 43849393 ~= 362666666) then\n        u2 = bit32.bxor(u2, 2086666329)\n    end\n\n    if v4419 and not (u2 == 461580049) then\n        i'

=== 6. VM BUFFER ANALYSIS ===
  size 1859437; entropy whole 8.000 b/B (max 8.0)
  entropy first 64k 7.994; last 64k 7.997
  printable runs >=6 chars: 3108; total bytes in runs: 20471
  top 30 repeated strings:
         3x  b'Gp=>C\\Y'
         1x  b'|triBc=c'
         1x  b"gnk-u#'"
         1x  b"=Lwsd'"
         1x  b'~ueM.>}'
         1x  b'5T\\XV5J'
         1x  b"=''pLp"
         1x  b'_/4(a~o'
         1x  b's%X1qnd'
         1x  b'N!YvBfU'
         1x  b'~~kLSv%'
         1x  b'FhCT}"Y'
         1x  b"/uZ` 'mq="
         1x  b'"DFU `.'
         1x  b'~;Fw}U'
         1x  b'8SOY:5'
         1x  b'7Dkp"@:'
         1x  b'c_<C{~:'
         1x  b'2=SEU4l>p'
         1x  b'5qGph9'
         1x  b'3e+?yN'
         1x  b'g3pmb*'
         1x  b"[wUkz'"
         1x  b'*8p`X!G--'
         1x  b'g[jo3Rwqfp'
         1x  b'[AepkE'
         1x  b'Yt>ybQ%k'
         1x  b'm0je-{}'
         1x  b"I\\U'k;)"
         1x  b'OMTd6ETd'
  keyword hits in buffer: {}
  URLs in buffer: 0; first 10: []
  cross-check: top200 clean literals found in buffer: 0/200

=== 7. AUX FILES ===
  HIVE head 160: b'local WEBHOOK = "YOUR_DISCORD_WEBHOOK_URL"\n\ndo local K2=0;for E=1,3 do for pe=1,4 do if pe==3 then break;end;end;K2=K2+E;end;end;local iS=(if (3937~=389) then "'
  HIVE mentions atlas: False
  remote OBF == local OBF: True
  remote README == local README: True
````

## pass B - VM register-global dispatch, extended API battery, guard counts, CLEAN _G interface, endpoint contexts

Source: `phase2-pass3.txt`

````text
=== VM register-global dispatch (x[?[f]] = <identifier>) ===
  total assignments: 194, unique identifiers: 75
  CFrame                       4
  DateTime                     1
  Em                           4
  Enum                         4
  Instance                     4
  Path2DControlPoint           1
  Random                       1
  RaycastParams                2
  TweenInfo                    4
  UDim2                        4
  Vector2                      3
  Vector3                      4
  _G                           4
  cloneref                     1
  color                        2
  coroutine                    1
  debug                        4
  delfile                      1
  desc                         1
  error                        4
  fireclickdetector            1
  firesignal                   2
  game                         4
  getconnections               1
  gethui                       1
  getthreadidentity            1
  getupvalue                   2
  gummylair                    1
  handleMondoChick             1
  hookfunction                 3
  http_request                 2
  httprequest                  4
  identifyexecutor             2
  ipairs                       4
  iscclosure                   1
  isfile                       4
  isfolder                     1
  isfunctionhooked             4
  islclosure                   1
  listenerName                 1
  listfiles                    1
  loadstring                   3
  makefolder                   1
  math                         4
  mob                          1
  nearestnew                   1
  nearestoverlap               1
  newcclosure                  3
  next                         2
  not                          5
  os                           4
  pairs                        4
  pcall                        4
  rawequal                     1
  rawlen                       1
  readfile                     4
  require                      4
  restorefunction              3
  scratch                      1
  setclipboard                 2
  setthreadidentity            3
  settings                     1
  stopMovement                 4
  string                       4
  table                        4
  task                         4
  tonumber                     4
  tool                         1
  tostring                     4
  type                         3
  utf8                         4
  wait                         1
  warn                         4
  workspace                    4
  writefile                    4

=== Extended battery (VMsrc / CLEAN) ===
  restorefunction        VMsrc   4   CLEAN   6
  isfunctionhooked       VMsrc  14   CLEAN  17
  getupvalue             VMsrc   2   CLEAN   3
  httprequest            VMsrc   5   CLEAN  14
  rejoin                 VMsrc   0   CLEAN   2
  newcclosure            VMsrc   5   CLEAN   4

=== Guard (_G.loading) counts ===
  OBF: 2
  VMsrc: 0
  CLEAN: 0
  OBF guard ctx: b'Luraph Obfuscator [https://lura.ph/]\nif _G.loading then return end _G.loading = true if not getthrea'

=== CLEAN _G.* usage ===
  {'atlas': 1, 'unlocktween': 1, 'background': 1, 'uicolor': 3, 'serverurl': 2, 'weburl': 2, 'githuburl': 2, 'disablehive': 1, 'hive': 2}

  isfunctionhooked ctx: b'then return;else local M,Q=pcall(function()local h,T,k=3;while true do if h<=2 then if h<=0 then local P=require(s[1].LocalFX).ClientRun;if isfunctionhooked(P)then h=2;else h,k=5,P;end;elseif h<=1 the'

  -- gumtune --
    b'bility is active")\n    end\nend\n\nlocal function v271(v272)\n    return function()\n        setclipboard("https://gumtune.net")\n        v272.Notify("Dashboard", "Copied dashboard link to clipboard")\n    end\nend\n\nlocal function v273(v274)\n    re'
    b'                       v4203.Method = "POST"\n                                        v4203.Url = "https://api.gumtune.net/logs/batch_new"\n                                        v4203.Body = u11:JSONEncode({roblox_account_id = tostring(u12.'
  -- 88.99.190.15 --
    b'f v4422 then\n            if _G.serverurl then\n                v4424 = _G.serverurl .. "/" .. v4421 or "http://88.99.190.15/" .. v4421\n            else\n                v4424 = "http://88.99.190.15/" .. v4421\n            end\n\n            retu'
    b'serverurl .. "/" .. v4421 or "http://88.99.190.15/" .. v4421\n            else\n                v4424 = "http://88.99.190.15/" .. v4421\n            end\n\n            return v4424\n        end\n\n        v4424 = _G.weburl\n        v4423 = not v4423'
  -- 192.168.0.18 --
    b'= v4421 == "script.lua"\n\n    if v4423 then\n        v4423 = false\n    elseif v4423 then\n        return "http://192.168.0.18:8080/script.lua"\n    end\n\n    local v4424\n\n    if v4421 ~= "script.lua" and v4421 ~= "hivehub.lua" then\n        if v4'

  CLEAN 'rejoin(' calls: 0
  VM src 'rejoin' count: 0, 'rejoin(' calls: 0

  VMsrc 'getgenv': 0
  VMsrc 'rawget': 1
  VMsrc 'getfenv': 0
  VMsrc '_G.': 0
  VMsrc 'shared': 0
  VMsrc 'print': 0
  VMsrc 'warn': 5
````

## pass C - VM named entries and boot context, CLEAN stats, service access, URLs, keyword battery, top literals

Source: `phase2-supp.txt`

````text
=== VM src named entries (name=function) ===
  named function entries: Counter({'U': 1, 'Hl': 1, 'Sx': 1, 'hx': 1, 'yl': 1, 'w': 1, 'N': 1, 'k': 1, 'Tx': 1, 'Yx': 1, 'ex': 1, 'jx': 1, 'cx': 1, 'sx': 1, 'Nl': 1, 'u': 1, 'tx': 1, 'wl': 1, 'Jx': 1, 'Pl': 1, 'rl': 1, 'A': 1, 'j': 1, 'D': 1, 'Fx': 1, 'wx': 1, 'mx': 1, 'bx': 1, 'h': 1, 'Lx': 1, '__index': 1, 'Y': 1, 'al': 1, 'I': 1, 'gl': 1, 'kx': 1, '_x': 1, 'Nx': 1, 'W': 1, 'n': 1, 'm': 1, 'p': 1, 'R': 1, 'H': 1, 'Cx': 1, 'Ix': 1, 'Ax': 1, 'V': 1, 'E': 1, 'Bl': 1, 'Kx': 1, 'Jl': 1, 'c': 1, 'Gx': 1, 'fl': 1, 'd': 1, 'z': 1, 'Zl': 1, 'q': 1, 't': 1, 'Ux': 1, 'Q': 1, '_': 1, 'l': 1, 'J': 1, 'Gl': 1, 'b': 1, 'Ex': 1, 'Ol': 1, 'lx': 1, 'dx': 1, 'nl': 1, 'jl': 1, 'cl': 1, 'ax': 1, 'Xx': 1, 'zx': 1, 'yx': 1, 'ol': 1, 'r': 1, 'fx': 1, 'nx': 1, 'O': 1, 'C': 1, 'px': 1, 'i': 1, 'Ll': 1, 'dl': 1, 'Qx': 1, 'Mx': 1, 'M': 1, 'B': 1, 'ox': 1, 'zl': 1, 'g': 1, 'P': 1, 'T': 1, 'Rx': 1, 'xx': 1, 'Hx': 1, 's': 1, 'rx': 1, 'ux': 1, 'Wx': 1, 'ml': 1, 'F': 1, 'Ox': 1, 'gx': 1, 'v': 1, 'ul': 1, 'ix': 1, 'Xl': 1, 'S': 1, 'el': 1, 'qx': 1, 'kl': 1, 'K': 1, 'G': 1, 'Vx': 1, 'Px': 1, 'Bx': 1, 'xl': 1, 'Zx': 1, 'a': 1, 'Dx': 1, 'il': 1, 'Wl': 1, 'Fl': 1, 'y': 1, 'L': 1, '_l': 1, 'vl': 1, 'sl': 1, 'x': 1, 'Sl': 1, 'vx': 1})
  ul context: b'ul=function(E,...)local s,M,Q,Y,p,h,T,k,P,J,e=E:sl();local o,n,g,N,C,R,u,S,d,Z,_=M,Q,E[110](...),Y,p,h,T,k,P,J,e;while s do if o<=17 then if o<=8 then if o<=3 then o,n,C,u,d=E:zl(o,d,u,R,S,n,C,N);elseif o<=5 then P=E[110](E:dl(C,n,u,N,S,o,R,d,E:jl(g)));T,k,J,M'
  'while true do' in src: 228
  hookfunction ctx: b'ets).CreatePlayerAmulets;if isfunctionhooked(P)then h=1;else h,k=4,P;end;elseif h<=4 then hookfunction(k,function()end);s[2].list[k]=true;h=1;else T=nil;T=hookfunction(k,function(.'
  gethui ctx: b'[Y[f]]=x[J[f]]*x[s[f]];end;else if Mm>=82 then if Mm~=83 then x[J[f]]=gethui;else x[J[f]]=restorefunction;end;else if Mm==81 then x[J[f]]=x['
  isfolder ctx: b'return x[J[f]],x[p[f]];end;else if Q>=101 then if Q~=102 then x[s[f]]=isfolder;else f=if x[J[f]]<h[f]then f else s[f];end;else x[J[f]]=getup'
  iscclosure ctx: b']]=x[s[f]]-x[Y[f]];end;end;else if T>=147 then if T==148 then x[p[f]]=iscclosure;else f=x[Y[f]];end;else if T~=146 then x[p[f]]=s[f]-x[Y[f]]'
  listfiles ctx: b'T+g-1,1,u);e[6]=u;e[5]=1;d[T]=nil;end;end;end;end;return;else x[s[f]]=listfiles;end;elseif Q~=169 then x[s[f]]=A(x[J[f]],h[f]);else for T=p['

=== CLEAN line endings ===
  \r count: 1, \n count: 78
  normalized lines: 67705

=== CLEAN service access ===
  'GetService' total: 3
  services: {}
  ctx: b'     v4426 = cloneref\n        local v4427 = table.pack(game:GetService(v4425))\n        v4426 = v4426(unpack(v4427, 1, v4427.n)) or game:GetS'
  ctx: b'))\n        v4426 = v4426(unpack(v4427, 1, v4427.n)) or game:GetService(v4425)\n    else\n        v4426 = game:GetService(v4425)\n    end\n\n    r'
  ctx: b'n)) or game:GetService(v4425)\n    else\n        v4426 = game:GetService(v4425)\n    end\n\n    return v4426\nend\n\nv1068[277] = function(...)\n    '

=== CLEAN URLs ===
    3x http://www.roblox.com/asset/
    3x https://api.gumtune.net/logs/batch_new
    2x http://88.99.190.15/
    2x https://chris12089.github.io/atlas/
    2x https://raw.githubusercontent.com/Chris12089/atlasbss/main/
    2x https://api.gumtune.net/accounts
    1x https://gumtune.net
    1x http://192.168.0.18
    1x https://api.gumtune.net/accounts/

=== CLEAN _G interface ===
  {}

=== CLEAN keyword battery ===
  Window           3
  Toggle           8
  Slider           1
  Dropdown         5
  Notify           127
  Tab              7
  Icon             68
  Button           171
  Label            52
  TextBox          35
  Sprout           19
  Vicious          5
  Field            229
  Fields           29
  King             8
  Ant              48
  Snail            12
  Converters       1
  Memory           19
  Bubble           24
  Mondo            3
  Tide             1
  Pop              83
  Star             97
  Gumdrop          24
  Treat            16
  Micro            3
  Beetle           14
  Pollen           17
  Honey            471
  BSS              3
  Rejoin           2
  rejoin           2
  Auto             232
  Farm             10
  webhook          99
  Webhook          3
  version          4
  update           1
  config           19
  Config           17
  Theme            18
  Fly              1
  Honeycomb        81
  Stinger          32
  Booster          26

=== CLEAN contexts ===
  -- rejoin (2 shown) --
    b'               u3.Notify("Auto Rejoin", "If you join a vip from a link you will rejoin a\\npublic server.\\nAre you sure you want to enable it?")\n            end\n        else\n       '
    b'e)\n            u3.Notify("Auto Rejoin", "If you join a vip from a link you will rejoin a\\npublic server.\\nAre you sure you want to enable it?")\n        end\n    end\nend\n\nv1068[20] ='
  -- writefile (2 shown) --
    b'            local v1171 = table.pack(u2:JSONEncode(JSONDecode))\n                writefile(v1170, unpack(v1171, 1, v1171.n))\n                u1.Notify("Config", "Imported config as '
    b'l v1178 = 2 + v1176.n - 1\n                local v1179 = v1176.n\n                writefile(v1174, unpack(v1177, 1, v1177.n))\n            end\n        else\n            local v1180 = "'
  -- request (2 shown) --
    b'ostring(u12.UserId), logs = v4171})\n                                        httprequest(v4203, "Failed to send logs to dashboard:")\n                                    end\n\n       '
    b' = tostring(u12.UserId), logs = v4171})\n                                    httprequest(v4233, "Failed to send logs to dashboard:")\n                                end\n\n           '
  -- weburl (2 shown) --
    b'v4421\n            end\n\n            return v4424\n        end\n\n        v4424 = _G.weburl\n        v4423 = not v4423\n\n        if v4423 then\n            if v4424 then\n                v4'
    b'423\n\n        if v4423 then\n            if v4424 then\n                v4423 = _G.weburl .. "/" .. v4421 or "https://chris12089.github.io/atlas/" .. v4421\n            else\n          '
  -- identifyexecutor (4 shown) --
    b'CoreStats.graphurl\n\n            if CoreStats ~= "" then\n                v5020 = identifyexecutor\n\n                if v5020 then\n                    return v4997.L204_680()\n        '
    b'n v4997.L204_164()\n    end\n\n    v4997.L204_680 = function()\n        CoreStats = identifyexecutor\n        v5020 = CoreStats()\n        return v4997.L204_520()\n    end\n\n    v4997.L204'
    b'7.Text\n                v5063.pollenpersec = v5057\n                local v5065 = identifyexecutor\n\n                if v5065 then\n                    v5065 = identifyexecutor()\n     '
    b'5 = identifyexecutor\n\n                if v5065 then\n                    v5065 = identifyexecutor()\n                end\n\n                v5056 = nil\n                local v5066\n    '
  -- hookfunction (3 shown) --
    b'oked(ClientCall) then\n                    local v286\n                    v286 = hookfunction(ClientCall, function(...)\n                        local v287 = {}\n                     '
    b'316 <= 4 then\n                        v317 = nil\n                        v317 = hookfunction(v318.Spawn, function(...)\n                            if ... then\n                     '
    b'                       end\n                        end)\n                        hookfunction(v318.AnimateCollect, function()\n\n                        end)\n                        h'

=== CLEAN top literals (>=5 chars) ===
   79x return
   38x Materials
   27x Auto Royal Jelly
   25x Stinger
   25x Autofarm
   23x HumanoidRootPart
   22x Demon Mask
   22x Red Cannon
   21x Royal Jelly
   21x Tween
   21x Auto Mutations
   21x Fire the Red Cannon
   20x Coconut Field
   19x Mountain Top Field
   19x RBC Materials
   19x RBC Upgrades
   18x Auto Sticker Stacker
   18x Honeycomb
   18x Content-Type
   17x Custom Pattern
   16x Mutations
   16x number
   15x Stop Everything
   15x Stick Bug
   15x Gumdrops
   14x No bee selected
   14x PlayerSettingsEvent
   14x Auto 
   14x table
   14x Quests Done
   13x .json
   13x BQs To Delete
   13x application/json
   12x Config
   12x Totals
   12x Wind Shrine
   12x L204_225
   12x TextButton
   11x  .. v1229 .. 
   11x L204_89
   11x Auto Star Amulet
   11x Scorching Star Aura
   11x DiscoveredBees
   11x EggUses
   11x ConstructHiveCellFromEgg
   11x Pine Tree Forest
   11x Auto Planters
   10x atlas/
   10x Basic
   10x ItemPackageEvent
   10x RoyalJelly
   10x Blue Field Booster
   10x Common
   10x Honey Wreath
   10x No stickers selected
   10x L139_645
    9x Frame
    9x Commando Chick
    9x Auto Moon Amulet
    9x Blender
````
