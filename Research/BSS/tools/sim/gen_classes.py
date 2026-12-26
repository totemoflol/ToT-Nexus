# gen_classes.py Full-API-Dump.json : writes mock/classes.luau (class members, types, defaults, enums).
import json, os, re, sys
D = os.path.dirname(os.path.abspath(__file__))
f = json.load(open(sys.argv[1]))
C = {x['Name']: x for x in f['Classes']}
WANT = """Instance DataModel Workspace Players Player PlayerGui PlayerScripts CoreGui StarterGui ReplicatedStorage ReplicatedFirst
Lighting TweenService RunService UserInputService GuiService LogService VirtualUser VirtualInputManager Stats HttpService
TeleportService NetworkClient NetworkServer Debris MarketplaceService SoundService ContextActionService TextService CollectionService ServerStorage
Folder Model Configuration Part MeshPart UnionOperation WedgePart Terrain Decal Texture ParticleEmitter Beam Trail Fire Smoke Sparkles
Attachment AlignPosition AlignOrientation BodyVelocity BodyGyro BodyPosition Humanoid Animator Backpack DialogChoice VehicleSeat Tool Accessory Camera
StringValue NumberValue IntValue BoolValue ObjectValue Vector3Value CFrameValue Color3Value DoubleConstrainedValue
RemoteEvent RemoteFunction BindableEvent BindableFunction ModuleScript LocalScript Script
ScreenGui SurfaceGui BillboardGui Frame TextLabel TextButton TextBox ImageLabel ImageButton ScrollingFrame ViewportFrame CanvasGroup
UIGradient UIStroke UICorner UIScale UIListLayout UIGridLayout UIPadding UIAspectRatioConstraint UISizeConstraint UITextSizeConstraint UIFlexItem
Tween Sound Atmosphere Sky BloomEffect ColorCorrectionEffect BlurEffect SunRaysEffect DepthOfFieldEffect PostEffect
InputObject PlayerMouse Mouse ContentProvider StarterPlayer Highlight SurfaceLight PointLight SpotLight UIDragDetector UIPageLayout UITableLayout
TouchTransmitter SpecialMesh WeldConstraint Weld Motor6D ClickDetector ProximityPrompt PlayerModule ClientReplicator StatsItem PerformanceStats""".split()
names = set()
for n in WANT:
    while n in C:
        names.add(n)
        n = C[n]['Superclass']
MANUAL = {
 'GuiObject': dict(Active='false', AnchorPoint='V2(0,0)', AutomaticSize='E("AutomaticSize","None")', BackgroundColor3='RGB(163,162,165)', BackgroundTransparency='0', BorderColor3='RGB(27,42,53)', BorderMode='E("BorderMode","Outline")', BorderSizePixel='1', ClipsDescendants='false', Draggable='false', Interactable='true', LayoutOrder='0', Position='U2(0,0,0,0)', Rotation='0', Selectable='false', SelectionOrder='0', Size='U2(0,0,0,0)', SizeConstraint='E("SizeConstraint","RelativeXY")', Visible='true', ZIndex='1'),
 'GuiBase2d': dict(AutoLocalize='true'),
 'GuiButton': dict(AutoButtonColor='true', Modal='false', Selected='false'),
 'LayerCollector': dict(Enabled='true', ResetOnSpawn='true', ZIndexBehavior='E("ZIndexBehavior","Global")'),
 'Instance': dict(Archivable='true', Name='""'),
 'BasePart': dict(Anchored='false', CanCollide='true', CanQuery='true', CanTouch='true', CastShadow='true', CFrame='CF()', Color='RGB(163,162,165)', LocalTransparencyModifier='0', Massless='false', Material='E("Material","Plastic")', Reflectance='0', RootPriority='0', Size='V3(4,1.2,2)', Transparency='0', AssemblyLinearVelocity='V3(0,0,0)', AssemblyAngularVelocity='V3(0,0,0)', Position='V3(0,0,0)', Orientation='V3(0,0,0)', CollisionGroup='"Default"'),
 'FormFactorPart': {}, 'PVInstance': {},
 'ValueBase': {}, 'PostEffect': dict(Enabled='true'),
 'UIGridStyleLayout': dict(FillDirection='E("FillDirection","Horizontal")', HorizontalAlignment='E("HorizontalAlignment","Left")', SortOrder='E("SortOrder","Name")', VerticalAlignment='E("VerticalAlignment","Top")'),
 'Constraint': dict(Enabled='true', Visible='false'), 'BodyMover': {},
 'FaceInstance': dict(Face='E("NormalId","Front")'),
 'LuaSourceContainer': {}, 'BaseScript': dict(Enabled='true', Disabled='false'),
}
TERRAIN = dict(WaterWaveSize='0.15', WaterWaveSpeed='10', WaterReflectance='1', WaterTransparency='0.3', Decoration='true', WaterColor='RGB(12,84,92)')
SERVICE_DEFAULTS = {
 'Lighting': dict(GlobalShadows='true', FogEnd='100000', FogStart='0', Brightness='2', ClockTime='14', EnvironmentDiffuseScale='0', EnvironmentSpecularScale='0', ExposureCompensation='0', Ambient='RGB(0,0,0)', OutdoorAmbient='RGB(127,127,127)', FogColor='RGB(191,191,191)', ShadowSoftness='0.2', ColorShift_Top='RGB(0,0,0)', ColorShift_Bottom='RGB(0,0,0)', GeographicLatitude='41.7', TimeOfDay='"14:00:00"'),
 'Terrain': TERRAIN,
 'UserInputService': dict(MouseBehavior='E("MouseBehavior","Default")', MouseIconEnabled='true', MouseDeltaSensitivity='1', TouchEnabled='false', KeyboardEnabled='true', MouseEnabled='true', GamepadEnabled='false'),
 'Workspace': dict(Gravity='196.2', FallenPartsDestroyHeight='-500', DistributedGameTime='0', StreamingEnabled='false'),
 'Player': dict(CameraMinZoomDistance='0.5', CameraMaxZoomDistance='128', DevEnableMouseLock='true', UserId='0', DisplayName='""', AccountAge='500'),
 'Camera': dict(ViewportSize='V2(1280,720)', FieldOfView='70', CFrame='CF()', CameraType='E("CameraType","Custom")'),
 'DataModel': dict(PlaceId='1537690962', GameId='601130232', JobId='"job"', PlaceVersion='625', CreatorId='1'),
 'InputObject': dict(Delta='V3(0,0,0)', Position='V3(0,0,0)', KeyCode='E("KeyCode","Unknown")', UserInputState='E("UserInputState","None")', UserInputType='E("UserInputType","None")'),
 'Mouse': dict(Icon='""'),
 'GuiService': dict(TouchControlsEnabled='true', MenuIsOpen='false'),
 'Humanoid': dict(Health='100', MaxHealth='100', WalkSpeed='16', JumpPower='50', JumpHeight='7.2', UseJumpPower='true', HipHeight='2', Jump='false', Sit='false', PlatformStand='false', AutoRotate='true', FloorMaterial='E("Material","Grass")', MoveDirection='V3(0,0,0)', WalkToPoint='V3(0,0,0)', DisplayName='""'),
}
def num(s):
    s = s.strip()
    low = s.lower()
    if low in ('inf', '+inf'): return 'math.huge'
    if low == '-inf': return '-math.huge'
    if low in ('nan', '-nan', '-nan(ind)', 'nan(ind)'): return '0'
    float(s)
    return s
def luastr(d):
    return '"' + ''.join(ch if 32 <= ord(ch) < 127 and ch not in '"\\' else ''.join('\\%03d' % b for b in ch.encode()) for ch in d) + '"'
def default(m):
    v, d = m['ValueType'], m.get('Default')
    if d is None or d.startswith('__api_dump'): return None
    cat, name = v['Category'], v['Name']
    try:
        if cat == 'Primitive':
            if name == 'bool': return d
            if name == 'string': return luastr(d)
            return num(d)
        if cat == 'Enum': return 'E(%s,%s)' % (json.dumps(name), json.dumps(d))
        parts = re.findall(r'-?(?:inf|nan|[0-9][0-9.e+-]*)', d)
        if name in ('ContentId', 'ProtectedString', 'BinaryString'): return luastr(d)
        if name == 'Vector2' : return 'V2(%s,%s)' % tuple(map(num, parts))
        if name == 'Vector3' : return 'V3(%s,%s,%s)' % tuple(map(num, parts))
        if name == 'UDim': return 'UD(%s,%s)' % tuple(map(num, parts))
        if name == 'UDim2': return 'U2(%s,%s,%s,%s)' % tuple(map(num, parts))
        if name == 'Color3': return 'C3(%s,%s,%s)' % tuple(map(num, parts))
        if name == 'Rect': return 'RECT(%s,%s,%s,%s)' % tuple(map(num, parts))
        if name == 'CFrame' or name == 'CoordinateFrame': return 'CF()'
        if name == 'NumberSequence': return 'NS(%s)' % ','.join(map(num, d.split()))
        if name == 'ColorSequence': return 'CS(%s)' % ','.join(map(num, d.split()))
        if name == 'NumberRange': return 'NR(%s)' % ','.join(map(num, d.split()))
    except Exception as e:
        sys.stderr.write('default? %s %r %s\n' % (m['Name'], d, e))
    return None
out = ['local function CLASSDATA(E,V2,V3,UD,U2,C3,RGB,RECT,CF,NS,CS,NR)\nreturn {\n']
for n in sorted(names):
    c = C[n]
    p, me, ev = [], [], []
    man = dict(MANUAL.get(n, {}))
    man.update(SERVICE_DEFAULTS.get(n, {}))
    for m in c['Members']:
        t = m['MemberType']
        tags = [x for x in (m.get('Tags') or []) if isinstance(x, str)]
        if t == 'Property':
            sec = m.get('Security') or {}
            fl = ''
            if 'ReadOnly' in tags: fl += 'r'
            if 'NotScriptable' in tags or (sec.get('Read') not in (None, 'None')): fl += 'x'
            elif sec.get('Write') not in (None, 'None'): fl += 'w'
            if 'Deprecated' in tags: fl += 'd'
            d = man.pop(m['Name'], None) or default(m)
            p.append('[%s]={%s,%s,%s,%s}' % (json.dumps(m['Name']), json.dumps(m['ValueType']['Category']), json.dumps(m['ValueType']['Name']), d or 'nil', json.dumps(fl)))
        elif t == 'Function':
            me.append('[%s]=true' % json.dumps(m['Name']))
        elif t == 'Event':
            ev.append('[%s]=true' % json.dumps(m['Name']))
        elif t == 'Callback':
            p.append('[%s]={"Callback","function",nil,""}' % json.dumps(m['Name']))
    for k in man:
        sys.stderr.write('manual default for unknown %s.%s\n' % (n, k))
    tags = [x for x in (c.get('Tags') or []) if isinstance(x, str)]
    out.append('[%s]={s=%s,nc=%s,p={%s},m={%s},e={%s}},\n' % (json.dumps(n), json.dumps(c['Superclass']), 'true' if 'NotCreatable' in tags else 'false', ','.join(p), ','.join(me), ','.join(ev)))
out.append('}\nend\n')
out.append('local ENUMDATA={\n')
for e in f['Enums']:
    out.append('[%s]={%s},\n' % (json.dumps(e['Name']), ','.join('{%s,%d%s}' % (json.dumps(i['Name']), i['Value'], ''.join(',' + json.dumps(x) for x in i.get('LegacyNames') or [])) for i in e['Items'])))
out.append('}\n')
# a list runs down unless told otherwise, unlike the other grid layouts
text = ''.join(out)
first = '["UIListLayout"]={s="UIGridStyleLayout",nc=false,p={'
assert first in text
text = text.replace(first, first + '["FillDirection"]={"Enum","FillDirection",E("FillDirection","Vertical"),""},')
open(D + '/mock/classes.luau', 'w').write('-- Generated by gen_classes.py from the Roblox API dump - do not edit.\n' + text)
print(len(names), 'classes', os.path.getsize(D + '/mock/classes.luau'), 'bytes')
missing = [n for n in WANT if n not in C]
print('not in dump:', missing)
