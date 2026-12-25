"""Writes the notice macOS shows when someone opens ToDoList.dmg, before it mounts.

It uses the disk image license-agreement window, with our own text and buttons.
Usage: make-dmg-notice.py <output.plist>
"""
import plistlib,struct,sys
p=lambda s: bytes([len(s.encode('mac_roman'))])+s.encode('mac_roman')
strs=["English","Got It","Cancel","Print","Save...","Please read this first. macOS will block To Do List the first time you open it. Click Got It to continue."]
STR=struct.pack('>H',len(strs))+b''.join(map(p,strs))
text="""READ THIS FIRST

macOS will block To Do List the first time you open it. This is expected: the app is free and is not registered with Apple.

You only need to do this once:

1. Drag To Do List into Applications, then open it.
2. When macOS says it was blocked, click Done. Do not click Move to Trash.
3. Open System Settings > Privacy & Security.
4. Scroll down and click Open Anyway, then confirm.

After that, it opens normally.

Click Got It to continue to the installer.
""".replace("\n","\r").encode('mac_roman')
LPic=struct.pack('>HHHHH',0,1,0,0,0)
r=lambda d,n:[{"Attributes":"0x0000","Data":d,"ID":"5000","Name":n}]
plistlib.dump({"LPic":r(LPic,""),"STR#":r(STR,"English"),"TEXT":r(text,"English")},open(sys.argv[1],"wb"))
