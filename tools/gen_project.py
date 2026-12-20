"""Writes the .yy files and the .yyp of a GameMaker project from the files that are there.

python gen_project.py <project folder> <project name>

Scripts, shaders, sounds and objects are found in their folders; project.json in the same folder says what the rooms
hold: {"rooms": {"rm_name": {"size": [w, h], "objects": ["obj_a"]}}, "persistent": ["obj_a"], "library": "folder name",
"library_prefix": "SkelPlayer"}. Scripts and shaders with that prefix go in the library folder, the rest under Demo.
"""
import glob, json, os, sys

ROOT, NAME = os.path.abspath(sys.argv[1]), sys.argv[2]
CFG = json.load(open(os.path.join(ROOT, "project.json")))
LIB, PRE = CFG["library"], CFG["library_prefix"].lower()
EVENTS = {"Create": 0, "Destroy": 1, "Alarm": 2, "Step": 3, "Collision": 4, "Keyboard": 5, "Mouse": 6, "Other": 7, "Draw": 8, "KeyPress": 9, "CleanUp": 12}


def out(path, data):
    os.makedirs(os.path.dirname(os.path.join(ROOT, path)), exist_ok=True)
    with open(os.path.join(ROOT, path), "w", newline="\n", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def res(kind, name, **more):
    return {f"${kind}": more.pop("tag", ""), "%Name": name, **more, "name": name, "resourceType": kind, "resourceVersion": "2.0"}


def parent(folder):
    return {"name": folder.split("/")[-1], "path": f"folders/{folder}.yy"}


def names(kind):
    return sorted(os.path.basename(p) for p in glob.glob(os.path.join(ROOT, kind, "*")) if os.path.isdir(p))


ref = lambda kind, n: {"name": n, "path": f"{kind}/{n}/{n}.yy"}
resources = []
is_lib = lambda n: n.lower().replace("shd_", "").startswith(PRE)

for n in names("scripts"):
    out(f"scripts/{n}/{n}.yy", res("GMScript", n, tag="v1", isCompatibility=False, isDnD=False, parent=parent(LIB if is_lib(n) else "Demo/Scripts")))
    resources.append(ref("scripts", n))
for n in names("shaders"):
    out(f"shaders/{n}/{n}.yy", res("GMShader", n, parent=parent(LIB if is_lib(n) else "Demo/Scripts"), type=1))
    resources.append(ref("shaders", n))
for n in names("sounds"):
    f = [os.path.basename(p) for p in glob.glob(os.path.join(ROOT, "sounds", n, "*")) if not p.endswith(".yy")][0]
    out(f"sounds/{n}/{n}.yy", res("GMSound", n, tag="v2", audioGroupId={"name": "audiogroup_default", "path": "audiogroups/audiogroup_default"}, bitDepth=1, channelFormat=0,
                                  compression=0, compressionQuality=4, conversionMode=0, duration=0.2, exportDir="", parent=parent("Demo/Sounds"), preload=True, sampleRate=44100, soundFile=f, volume=1.0))
    resources.append(ref("sounds", n))
for n in names("objects"):
    ev = []
    for p in sorted(glob.glob(os.path.join(ROOT, "objects", n, "*.gml"))):
        t, num = os.path.basename(p)[:-4].rsplit("_", 1)
        ev.append({"$GMEvent": "v1", "%Name": "", "collisionObjectId": None, "eventNum": int(num), "eventType": EVENTS[t], "isDnD": False, "name": "", "resourceType": "GMEvent", "resourceVersion": "2.0"})
    out(f"objects/{n}/{n}.yy", res("GMObject", n, eventList=ev, managed=True, overriddenProperties=[], parent=parent("Demo/Objects"), parentObjectId=None, persistent=n in CFG.get("persistent", []),
                                  physicsAngularDamping=0.1, physicsDensity=0.5, physicsFriction=0.2, physicsGroup=1, physicsKinematic=False, physicsLinearDamping=0.1, physicsObject=False,
                                  physicsRestitution=0.1, physicsSensor=False, physicsShape=1, physicsShapePoints=[], physicsStartAwake=True, properties=[], solid=False, spriteId=None,
                                  spriteMaskId=None, visible=True))
    resources.append(ref("objects", n))
for n, r in CFG["rooms"].items():
    w, h = r["size"]
    insts = [res("GMRInstance", f"inst_{n.upper()}_{i}", tag="v4", colour=4294967295, frozen=False, hasCreationCode=False, ignore=False, imageIndex=0, imageSpeed=1.0, inheritCode=False,
                 inheritedItemId=None, inheritItemSettings=False, isDnd=False, objectId=ref("objects", o), properties=[], rotation=0.0, scaleX=1.0, scaleY=1.0, x=0.0, y=0.0) for i, o in enumerate(r["objects"])]
    layer = dict(effectEnabled=True, effectType=None, gridX=32, gridY=32, hierarchyFrozen=False, inheritLayerDepth=False, inheritLayerSettings=False, inheritSubLayers=True, inheritVisibility=True,
                 layers=[], properties=[], userdefinedDepth=False, visible=True)
    view = dict(hborder=32, hport=h, hspeed=-1, hview=h, inherit=False, objectId=None, vborder=32, visible=False, vspeed=-1, wport=w, wview=w, xport=0, xview=0, yport=0, yview=0)
    out(f"rooms/{n}/{n}.yy", res("GMRoom", n, tag="v1", creationCodeFile="", inheritCode=False, inheritCreationOrder=False, inheritLayers=False,
                                instanceCreationOrder=[{"name": i["name"], "path": f"rooms/{n}/{n}.yy"} for i in insts], isDnd=False,
                                layers=[res("GMRInstanceLayer", "Instances", depth=0, instances=insts, **layer),
                                        res("GMRBackgroundLayer", "Background", animationFPS=30.0, animationSpeedType=0, colour=r.get("colour", 4292919966), depth=100, hspeed=0.0, htiled=False,
                                            spriteId=None, stretch=False, userdefinedAnimFPS=False, vspeed=0.0, vtiled=False, x=0, y=0, **layer)],
                                parent=parent("Demo/Rooms"), parentRoom=None,
                                physicsSettings=dict(inheritPhysicsSettings=False, PhysicsWorld=False, PhysicsWorldGravityX=0.0, PhysicsWorldGravityY=10.0, PhysicsWorldPixToMetres=0.1),
                                roomSettings=dict(Height=h, inheritRoomSettings=False, persistent=False, Width=w), sequenceId=None, views=[view] * 8,
                                viewSettings=dict(clearDisplayBuffer=True, clearViewBackground=False, enableViews=False, inheritViewSettings=False), volume=1.0))
    resources.append(ref("rooms", n))

included = []
for d, _, files in sorted(os.walk(os.path.join(ROOT, "datafiles"))):
    for f in sorted(files):
        included.append(res("GMIncludedFile", f, CopyToMask=-1, filePath=os.path.relpath(d, ROOT).replace("\\", "/")))
folders = [LIB, "Demo", "Demo/Objects", "Demo/Rooms", "Demo/Scripts", "Demo/Sounds"]
yyp = res("GMProject", NAME, tag="v1",
          AudioGroups=[res("GMAudioGroup", "audiogroup_default", tag="v1", exportDir="", targets=-1)], configs={"children": [], "name": "Default"}, defaultScriptType=0,
          Folders=[{"$GMFolder": "", "%Name": f.split("/")[-1], "folderPath": f"folders/{f}.yy", "name": f.split("/")[-1], "resourceType": "GMFolder", "resourceVersion": "2.0"} for f in folders],
          ForcedPrefabProjectReferences=[], IncludedFiles=included, isEcma=False, LibraryEmitters=[], MetaData={"IDEVersion": "2024.14.4.222"}, resources=[{"id": r} for r in resources],
          RoomOrderNodes=[{"roomId": ref("rooms", n)} for n in CFG["rooms"]], templateType="game",
          TextureGroups=[res("GMTextureGroup", "Default", autocrop=True, border=2, compressFormat="bz2", customOptions="", directory="", groupParent=None, isScaled=True, loadType="default", mipsToGenerate=0, targets=-1)])
out(f"{NAME}.yyp", yyp)
print(len(resources), "resources,", len(included), "included files")
