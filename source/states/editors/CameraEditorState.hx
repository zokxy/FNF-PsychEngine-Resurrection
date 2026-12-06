package states.editors;

import backend.ClientPrefs;
import backend.Conductor;
import backend.MemoryManager;
import backend.CoolUtil;
import backend.Mods;
import backend.MusicBeatState;
import backend.Paths;
import backend.Song;
import backend.Song.StrumLineData;
import backend.Song.SwagSong;
import backend.StageData;
import backend.StageData.StageFile;
import backend.WeekData;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.input.keyboard.FlxKey;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxStringUtil;
import haxe.Json;
import lime.system.Clipboard;
import objects.Character;
import openfl.display.BitmapData;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.geom.Rectangle;
import openfl.net.FileReference;
#if LUA_ALLOWED
import psychlua.LuaUtils;
#end
#if sys
import sys.FileSystem;
#end

using StringTools;

typedef ChartNote = {t:Float, who:Int, dir:Int, len:Float, alt:Bool, kind:Int};
typedef SongEntry = {name:String, mod:String, diffs:Array<String>};

class CamActor
{
	public var id:Int;
	public var lineID:Int;
	public var type:Int;
	public var charName:String;
	public var label:String;
	public var shortTag:String;
	public var luaWho:String;
	public var color:Int;
	public var secColor:Int;
	public var camOffX:Float = 0;
	public var camOffY:Float = 0;
	public var stageOffX:Float = 0;
	public var stageOffY:Float = 0;
	public var anchorX:Float = 640;
	public var anchorY:Float = 360;
	public var char:Character = null;
	public var marker:FlxSprite = null;
	public var singEndTime:Float = -1;
	public var vocalsSuffix:String = null;

	public function new(id:Int, lineID:Int, type:Int, charName:String)
	{
		this.id = id;
		this.lineID = lineID;
		this.type = type;
		this.charName = charName;
	}
}

class CamKeyframe
{
	public var uid:Int = 0;
	public var track:Int = 0;
	public var time:Float = 0;
	public var dur:Float = 500;
	public var ease:String = 'quadOut';

	public var targetMode:Int = -2;
	public var x:Float = 640;
	public var y:Float = 360;
	public var zoom:Float = 0.9;
	public var angle:Float = 0;

	public function new(track:Int = 0)
	{
		this.track = track;
	}

	public function clone(keepUid:Bool = false):CamKeyframe
	{
		var k = new CamKeyframe(track);
		if (keepUid) k.uid = uid;
		k.time = time;
		k.dur = dur;
		k.ease = ease;
		k.targetMode = targetMode;
		k.x = x;
		k.y = y;
		k.zoom = zoom;
		k.angle = angle;
		return k;
	}

	public inline function val():Float
		return track == 1 ? zoom : angle;
}

class EditorBtn
{
	public var x:Float;
	public var y:Float;
	public var w:Int;
	public var h:Int;
	public var bg:FlxSprite;
	public var label:FlxText;
	public var onClick:Void->Void;
	public var active:Bool = false;
	public var tag:String = '';

	public function new(x:Float, y:Float, w:Int, h:Int, bg:FlxSprite, label:FlxText, onClick:Void->Void)
	{
		this.x = x;
		this.y = y;
		this.w = w;
		this.h = h;
		this.bg = bg;
		this.label = label;
		this.onClick = onClick;
	}
}

class EditorNumBox
{
	public var x:Float;
	public var y:Float;
	public var w:Int;
	public var h:Int;
	public var bg:FlxSprite;
	public var title:FlxText;
	public var valTxt:FlxText;
	public var getter:Void->Float;
	public var setter:Float->Void;
	public var step:Float;
	public var decimals:Int;
	public var editing:Bool = false;
	public var buf:String = '';
	public var cur:Int = 0;

	public function new() {}
}

class CameraEditorState extends MusicBeatState
{
	static inline var TOP_H:Int = 38;
	static inline var INSP_X:Int = 960;
	static inline var INSP_Y:Int = 38;
	static inline var INSP_W:Int = 320;
	static inline var INSP_H:Int = 338;

	static inline var VIEW_CX:Float = 480.0;
	static inline var VIEW_CY:Float = 269.0;

	static inline var TL_Y:Int = 500;
	static inline var TL_W:Int = 1280;
	static inline var TL_H:Int = 220;
	static inline var TRACK_LEFT:Int = 92;
	static inline var SEC_Y:Int = 22;
	static inline var SEC_H:Int = 18;
	static inline var TRACK_H:Int = 36;
	static inline var SK_H:Int = 30;
	static inline var NOTE_ROW_Y:Int = 190;

	static inline var TM_XY:Int = -2;
	static inline var TM_AUTO:Int = -1;

	static var NOTE_TYPES:Array<String> = ['', 'Alt Animation', 'Hey!', 'Hurt Note', 'GF Sing', 'No Animation'];
	static var ACTOR_COLORS:Array<Int> = [0xFFA060D8, 0xFF4A90D9, 0xFF50B86C, 0xFFE09F3E, 0xFFE05A7A, 0xFF4AC8C8];
	static var ACTOR_SEC_COLORS:Array<Int> = [0xFF633A7A, 0xFF2B527A, 0xFF2B6B4A, 0xFF7A5520, 0xFF7A2D42, 0xFF246969];

	static inline var BTN_BASE:Int = 0xFF2D2D2D;
	static inline var BTN_ACTIVE:Int = 0xFF4A6FA5;
	static inline var BTN_HOVER:Int = 0xFF454545;

	static var TRACK_Y:Array<Int> = [74, 112, 150, 42];
	static var TRACK_COLORS:Array<Int> = [0xFF4A90D9, 0xFF50B86C, 0xFFD98A3C, 0xFFE0E0E0];
	static var TRACK_DARK:Array<Int> = [0xFF223D59, 0xFF224D2E, 0xFF593A1A, 0xFF666666];
	static var TRACK_SEL:Array<Int> = [0xFF7CB8F5, 0xFF82E09B, 0xFFF5B673, 0xFFFFFFFF];

	static var SNAP_DIVS:Array<Int> = [1, 2, 4, 8, 16, 0];
	static var SING_DIRS:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	var camGame:FlxCamera;
	var camUI:FlxCamera;
	var stageGroup:FlxGroup;
	var charGroup:FlxGroup;
	var markerGroup:FlxGroup;

	var gizmoLive:FlxSprite;
	var gizmoTarget:FlxSprite;

	var tlCanvas:FlxSprite;
	var curveCanvas:FlxSprite;
	var rectHelper:Rectangle = new Rectangle();
	var uiMouse:FlxPoint = FlxPoint.get();

	var btns:Array<EditorBtn> = [];
	var easeBtns:Array<EditorBtn> = [];
	var easeGroup:FlxGroup;
	var popHover:String = '';

	var btnTargetAuto:EditorBtn;
	var btnTargetXY:EditorBtn;
	var btnTargetActor:EditorBtn;
	var pickerActorIdx:Int = 0;

	var btnEase:EditorBtn;
	var btnAddSec:EditorBtn;
	var btnSave:EditorBtn;
	var btnDiff:EditorBtn;
	var btnPlay:EditorBtn;
	var btnViewMode:EditorBtn;
	var btnBop:EditorBtn;
	var btnSnap:EditorBtn;
	var btnAddPos:EditorBtn;
	var btnAddZoom:EditorBtn;
	var btnAddAngle:EditorBtn;

	var secBound:Array<Int> = [];
	var secVirt:Array<CamKeyframe> = [];
	var secVirtVer:Int = -1;
	var effPos:Array<CamKeyframe> = [];
	var effVer:Int = -1;
	var secHidden:Array<Float> = [];

	var nbRepKey:Int = -1;
	var nbRepT:Float = 0;

	var dlgGroup:FlxGroup;
	var dlgBtns:Array<EditorBtn> = [];
	var dlgAfter:Void->Void = null;
	var numBoxes:Array<EditorNumBox> = [];
	var rulerTexts:Array<FlxText> = [];
	var blockTexts:Array<FlxText> = [];

	var topSongTxt:FlxText;
	var topTimeTxt:FlxText;
	var statusTxt:FlxText;
	var statusTimer:Float = 0;
	var activeNumBox:EditorNumBox = null;

	var curSongName:String = null;
	var curModDir:String = '';
	var curDiff:String = 'normal';
	var availableDiffs:Array<String> = ['easy', 'normal', 'hard'];
	var diffIdx:Int = 1;

	var songData:SwagSong = null;
	var stageName:String = 'stage';
	var stageData:StageFile = null;
	var defaultCamZoom:Float = 0.9;
	var camSpeed:Float = 1.0;

	var inst:FlxSound = null;
	var vox:Array<FlxSound> = [];
	var voxNames:Array<String> = [];
	var isPlaying:Bool = false;
	var songPos:Float = 0;
	var songLen:Float = 60000;

	var actors:Array<CamActor> = [];
	var oppActorIdx:Int = 0;
	var playerActorIdx:Int = 1;
	var gfActorIdx:Int = -1;

	var secTimes:Array<Float> = [];
	var secTargetWho:Array<Int> = [];
	var beatTimes:Array<Float> = [];
	var chartNotes:Array<ChartNote> = [];
	var noteCursor:Int = 0;
	var lastBeatHit:Int = -1;

	var keyframes:Array<CamKeyframe> = [];
	var selected:CamKeyframe = null;
	var clipboard:CamKeyframe = null;
	var nextUid:Int = 1;
	var kfVer:Int = 0;
	var undoStack:Array<Array<CamKeyframe>> = [];
	var redoStack:Array<Array<CamKeyframe>> = [];
	var undoStamp:Float = -10;
	var escStamp:Float = -10;

	var liveX:Float = 640;
	var liveY:Float = 360;
	var liveZoom:Float = 0.9;
	var liveAngle:Float = 0;
	var bopZoomOffset:Float = 0;
	var enableBeatBop:Bool = true;

	var viewMode:Int = 0;
	var hideUIInFull:Bool = false;

	var freeCamX:Float = 640;
	var freeCamY:Float = 360;
	var freeCamZoom:Float = 0.5;

	var tlScrollMs:Float = -200;
	var tlZoomPxPerMs:Float = 0.12;
	var tlUserScrolledCooldown:Float = 0;
	var snapIndex:Int = 2;
	var tlSig:Array<Float> = [-1, -1, -1, -1];
	var playheadSpr:FlxSprite;
	var uiTextClock:Float = 0;
	var helpPage:Int = 0;

	var autoCacheDirty:Bool = true;
	var autoStartX:Array<Float> = [];
	var autoStartY:Array<Float> = [];
	var lastEvalT:Float = -1e12;
	var lastEvalVer:Int = -1;
	var _tmpX:Float = 0;
	var _tmpY:Float = 0;

	var fixCorners:Bool = true;

	var isPanningScene:Bool = false;
	var isDraggingGizmo:Bool = false;
	var gizmoDragOffX:Float = 0;
	var gizmoDragOffY:Float = 0;

	var isScrubbing:Bool = false;
	var wasPlayingBeforeScrub:Bool = false;
	var draggingKF:CamKeyframe = null;
	var resizingKF:CamKeyframe = null;
	var kfDragOffsetMs:Float = 0;

	var prevUiX:Float = 0;
	var prevUiY:Float = 0;
	var lastTlClickStamp:Float = 0;
	var lastTlClickX:Float = -999;

	var unsavedChanges:Bool = false;
	var clearConfirmStamp:Float = -100;
	var fileRef:FileReference = null;

	var modalGroup:FlxGroup;
	var songEntries:Array<SongEntry> = [];
	var modalRowTexts:Array<FlxText> = [];
	var modalInfoTxt:FlxText;
	var modalScroll:Int = 0;

	override function create()
	{
		FlxG.mouse.visible = true;
		if (FlxG.sound.music != null) FlxG.sound.music.stop();

		camGame = initPsychCamera();
		camGame.bgColor = 0xFF181818;

		camUI = new FlxCamera();
		camUI.bgColor.alpha = 0;
		FlxG.cameras.add(camUI, false);

		stageGroup = new FlxGroup();
		add(stageGroup);
		charGroup = new FlxGroup();
		add(charGroup);
		markerGroup = new FlxGroup();
		add(markerGroup);

		gizmoLive = makeCameraGizmo(ACTOR_COLORS[1], 4);
		gizmoTarget = makeCameraGizmo(FlxColor.YELLOW, 6);

		buildInterface();
		openSongModal();

		super.create();
	}

	override function destroy()
	{
		cleanupAudio();
		clearSceneObjects();
		clearLoadedSongAssets();
		cleanupFileRef();
		ClientPrefs.toggleVolumeKeys(true);
		uiMouse.put();
		super.destroy();
	}

	static function toPair(raw:Dynamic, dx:Float, dy:Float):Array<Float>
	{
		if (raw == null || !Std.isOfType(raw, Array)) return [dx, dy];
		var a:Array<Dynamic> = cast raw;
		if (a.length < 2) return [dx, dy];
		var x = Std.parseFloat(Std.string(a[0]));
		var y = Std.parseFloat(Std.string(a[1]));
		return [Math.isNaN(x) ? dx : x, Math.isNaN(y) ? dy : y];
	}

	inline function fill(bm:BitmapData, x:Float, y:Float, w:Float, h:Float, c:Int)
	{
		rectHelper.setTo(x, y, w, h);
		bm.fillRect(rectHelper, c);
	}

	function makeUISprite(x:Float, y:Float, w:Int, h:Int, col:Int, ?grp:FlxGroup):FlxSprite
	{
		var s = new FlxSprite(x, y);
		s.makeGraphic(1, 1, col);
		s.scale.set(w, h);
		s.updateHitbox();
		s.active = false;
		s.cameras = [camUI];
		s.scrollFactor.set(0, 0);
		if (grp != null) grp.add(s);
		else add(s);
		return s;
	}

	function makeUIText(x:Float, y:Float, w:Float, str:String, size:Int = 12, col:Int = FlxColor.WHITE, ?grp:FlxGroup):FlxText
	{
		var t = new FlxText(x, y, w, str, size);
		t.font = Paths.font('vcr.ttf');
		t.color = col;
		t.active = false;
		t.cameras = [camUI];
		t.scrollFactor.set();
		if (grp != null) grp.add(t);
		else add(t);
		return t;
	}

	function makeBtn(x:Float, y:Float, w:Int, h:Int, text:String, cb:Void->Void, fontSize:Int = 11):EditorBtn
	{
		var bg = makeUISprite(x, y, w, h, FlxColor.WHITE);
		bg.color = BTN_BASE;
		var lbl = makeUIText(x, y + Math.floor((h - fontSize) / 2) - 1, w, text, fontSize);
		lbl.alignment = CENTER;
		var b = new EditorBtn(x, y, w, h, bg, lbl, cb);
		btns.push(b);
		return b;
	}

	function makeNumBox(x:Float, y:Float, w:Int, labelStr:String, getter:Void->Float, setter:Float->Void, step:Float, dec:Int):EditorNumBox
	{
		var nb = new EditorNumBox();
		nb.x = x;
		nb.y = y + 14;
		nb.w = w;
		nb.h = 22;
		nb.getter = getter;
		nb.setter = setter;
		nb.step = step;
		nb.decimals = dec;

		nb.title = makeUIText(x, y, w, labelStr, 11, 0xFFAAAAAA);
		nb.bg = makeUISprite(x, nb.y, w, nb.h, FlxColor.WHITE);
		nb.bg.color = 0xFF141414;
		nb.valTxt = makeUIText(x + 6, nb.y + 4, w - 12, '-', 12);
		numBoxes.push(nb);
		return nb;
	}

	function kfBox(x:Float, y:Float, label:String, trNeed:Int, get:CamKeyframe->Float, fallback:Void->Float, set:CamKeyframe->Float->Void, step:Float, dec:Int)
	{
		makeNumBox(x, y, 144, label, () -> (selected != null && (trNeed < 0 || selected.track == trNeed || (trNeed == 0 && selected.track == 3))) ? get(selected) : fallback(), (v:Float) -> {
			editTrack(trNeed, k -> set(k, v));
		}, step, dec);
	}

	inline function isPosTrack(tr:Int):Bool
		return tr == 0 || tr == 3;

	inline function trH(tr:Int):Int
		return tr == 3 ? SK_H : TRACK_H;

	inline function actorAt(idx:Int):CamActor
	{
		if (actors.length == 0) return null;
		return actors[Std.int(FlxMath.bound(idx, 0, actors.length - 1))];
	}

	function actorByLine(lineID:Int):Int
	{
		for (i in 0...actors.length)
			if (actors[i].lineID == lineID) return i;
		return -1;
	}

	function targetTag(tm:Int):String
	{
		if (tm == TM_AUTO) return 'AUTO';
		if (tm == TM_XY) return 'XY';
		var a = actorAt(tm);
		return a != null ? a.shortTag : 'XY';
	}

	function secSig(k:CamKeyframe):String
		return '${k.targetMode}|${k.x}|${k.y}|${k.dur}|${k.ease}|${k.time}';

	function findSecBounds()
	{
		secBound = [];
		for (i in 0...secTimes.length)
			if (i == 0 || secTargetWho[i] != secTargetWho[i - 1]) secBound.push(i);
	}

	function findRealSecKf(si:Int):CamKeyframe
	{
		var tm = secTimes[si];
		for (k in keyframes)
			if (k.track == 3 && Math.abs(k.time - tm) < 1.0) return k;
		return null;
	}

	function updateSecVirt()
	{
		if (secVirtVer == kfVer) return;
		secVirtVer = kfVer;

		var selUid = (selected != null && selected.track == 3) ? selected.uid : 0;
		secVirt = [];
		for (si in secBound)
		{
			if (findRealSecKf(si) != null || hiddenIdx(secTimes[si]) >= 0) continue;
			var k = new CamKeyframe(3);
			k.uid = -1000 - si;
			k.time = secTimes[si];
			k.targetMode = secTargetWho[si];
			k.x = 0;
			k.y = 0;
			k.dur = 1250;
			k.ease = 'expoOut';
			secVirt.push(k);
			if (k.uid == selUid) selected = k;
		}

		if (selected != null && selected.track == 3 && !keyframes.contains(selected) && !secVirt.contains(selected))
			selected = null;
	}

	function keepSec(k:CamKeyframe)
	{
		if (k == null || k.track != 3 || keyframes.contains(k)) return;
		k.uid = nextUid++;
		keyframes.push(k);
		sortKeyframes();
		kfVer++;
	}

	function hiddenIdx(tm:Float):Int
	{
		for (i in 0...secHidden.length)
			if (Math.abs(secHidden[i] - tm) < 1.0) return i;
		return -1;
	}

	function hideBoundary(tm:Float)
	{
		if (hiddenIdx(tm) < 0) secHidden.push(tm);
	}

	function boundaryAt(tm:Float):Int
	{
		for (si in secBound)
			if (Math.abs(secTimes[si] - tm) < 1.0) return si;
		return -1;
	}

	function secKeyMoved(k:CamKeyframe, oldTime:Float)
	{
		if (k.track != 3 || Math.abs(k.time - oldTime) < 1.0) return;
		var si = boundaryAt(oldTime);
		if (si >= 0) hideBoundary(secTimes[si]);
	}

	function selectKF(k:CamKeyframe)
	{
		selected = k;
		if (k != null)
		{
			drawEaseCurve(k.ease);
			if (isPosTrack(k.track) && k.targetMode >= 0 && k.targetMode < actors.length)
				pickerActorIdx = k.targetMode;
		}
	}

	function pickSecKey()
	{
		if (curSongName == null) return;
		updateSecVirt();

		var all = secVirt.copy();
		for (k in keyframes)
			if (k.track == 3) all.push(k);
		if (all.length == 0)
		{
			addSecKeyAtTime(songPos);
			return;
		}
		all.sort((a, b) -> a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));

		var pick = all[0];
		for (k in all)
			if (k.time <= songPos + 1) pick = k;
		selectKF(pick);
		kfVer++;
	}

	function addSecKeyAtTime(tMs:Float)
	{
		if (curSongName == null) return;

		var tol = Math.max(250.0, 20.0 / tlZoomPxPerMs);
		for (si in secBound)
		{
			var st = secTimes[si];
			var hi = hiddenIdx(st);
			if (hi >= 0 && Math.abs(st - tMs) <= tol)
			{
				pushUndo();
				secHidden.splice(hi, 1);
				markDirty();
				updateSecVirt();
				for (v in secVirt)
					if (v.uid == -1000 - si) selectKF(v);
				notify('Section key restored');
				return;
			}
		}

		pushUndo();
		var tm = FlxMath.bound(snapMs(tMs), 0, songLen);
		var k = new CamKeyframe(3);
		k.uid = nextUid++;
		k.time = tm;
		if (secTimes.length > 0)
		{
			k.targetMode = secTargetWho[findSectionIdx(tm)];
			k.x = 0;
			k.y = 0;
		}
		else
		{
			k.targetMode = TM_XY;
			k.x = FlxMath.roundDecimal(liveX, 1);
			k.y = FlxMath.roundDecimal(liveY, 1);
		}
		k.dur = 1250;
		k.ease = 'expoOut';
		keyframes.push(k);
		sortKeyframes();
		selectKF(k);
		markDirty();
	}

	function buildEffPos()
	{
		effVer = kfVer;
		var real:Array<CamKeyframe> = [for (k in keyframes) if (isPosTrack(k.track)) k];
		var extra:Array<CamKeyframe> = [];

		for (sk in real)
		{
			if (sk.targetMode == TM_AUTO) continue;

			var endT = -1.0;
			for (si in secBound)
			{
				var bt = secTimes[si];
				if (bt > sk.time + 1.0 && bt >= sk.time + sk.dur - 1.0)
				{
					if (hiddenIdx(bt) < 0) endT = bt;
					break;
				}
			}
			if (endT < 0) continue;

			var blocked = false;
			for (k in real)
			{
				if (k != sk && k.time > sk.time && k.time <= endT + 0.5)
				{
					blocked = true;
					break;
				}
			}
			if (blocked) continue;

			var a = new CamKeyframe(0);
			a.uid = -1;
			a.time = endT;
			a.targetMode = TM_AUTO;
			a.x = 0;
			a.y = 0;
			a.dur = 0;
			a.ease = 'INSTANT';
			extra.push(a);
		}

		effPos = real.concat(extra);
		effPos.sort(compareKF);
	}

	function snapshot():Array<CamKeyframe>
	{
		var s = [for (k in keyframes) k.clone(true)];
		for (h in secHidden)
		{
			var m = new CamKeyframe(9);
			m.time = h;
			s.push(m);
		}
		return s;
	}

	function pushUndo()
	{
		var now = haxe.Timer.stamp();
		if (now - undoStamp < 0.35) return;
		undoStamp = now;
		undoStack.push(snapshot());
		if (undoStack.length > 60) undoStack.shift();
		redoStack = [];
	}

	function restoreSnapshot(snap:Array<CamKeyframe>)
	{
		var selUid = selected != null ? selected.uid : -1;
		keyframes = [];
		secHidden = [];
		for (k in snap)
		{
			if (k.track == 9) secHidden.push(k.time);
			else keyframes.push(k);
		}
		selected = null;
		for (k in keyframes)
			if (k.uid == selUid) selectKF(k);
		undoStamp = -10;
		markDirty();
	}

	function undo()
	{
		if (undoStack.length == 0) return;
		redoStack.push(snapshot());
		restoreSnapshot(undoStack.pop());
		notify('Undo');
	}

	function redo()
	{
		if (redoStack.length == 0) return;
		undoStack.push(snapshot());
		restoreSnapshot(redoStack.pop());
		notify('Redo');
	}

	function editTrack(trNeed:Int, fn:CamKeyframe->Void)
	{
		pushUndo();
		if (selected == null || (trNeed >= 0 && selected.track != trNeed && !(trNeed == 0 && selected.track == 3)))
			addAtPlayhead(trNeed >= 0 ? trNeed : 0);
		if (selected == null) return;

		var sk = selected;
		var before = sk.track == 3 ? secSig(sk) : '';
		var beforeT = sk.time;
		fn(sk);
		if (sk.track == 3)
		{
			if (secSig(sk) == before && !keyframes.contains(sk)) return;
			keepSec(sk);
			secKeyMoved(sk, beforeT);
		}
		markDirty();
	}

	function makeCrossMarker(col:Int):FlxSprite
	{
		var s = new FlxSprite().makeGraphic(28, 28, FlxColor.TRANSPARENT, true);
		fill(s.pixels, 12, 0, 4, 28, col);
		fill(s.pixels, 0, 12, 28, 4, col);
		s.dirty = true;
		s.active = false;
		s.cameras = [camGame];
		markerGroup.add(s);
		return s;
	}

	function makeCameraGizmo(col:Int, border:Int):FlxSprite
	{
		var s = new FlxSprite().makeGraphic(640, 360, FlxColor.TRANSPARENT, true);
		var bm = s.pixels;
		var b = Std.int(border / 2);
		fill(bm, 0, 0, 640, b, col);
		fill(bm, 0, 360 - b, 640, b, col);
		fill(bm, 0, 0, b, 360, col);
		fill(bm, 640 - b, 0, b, 360, col);
		fill(bm, 302, 179, 36, 2, col);
		fill(bm, 319, 162, 2, 36, col);
		fill(bm, 313, 0, 14, 9, col);
		s.dirty = true;
		s.active = false;
		s.cameras = [camGame];
		add(s);
		return s;
	}

	function buildInterface()
	{
		makeUISprite(0, 0, 1280, TOP_H, 0xFF1A1A1A).alpha = 0.92;

		makeBtn(8, 6, 86, 26, 'Songs...', openSongModal, 12);
		btnDiff = makeBtn(100, 6, 74, 26, 'Diff: N', cycleDifficulty);
		btnPlay = makeBtn(184, 6, 76, 26, 'Play', togglePlayback, 12);
		btnViewMode = makeBtn(266, 6, 114, 26, 'View: FREE', cycleViewMode);
		btnBop = makeBtn(386, 6, 96, 26, 'Bop: ON', () -> enableBeatBop = !enableBeatBop);
		btnSnap = makeBtn(488, 6, 96, 26, 'Snap: 1/4', () -> snapIndex = (snapIndex + 1) % SNAP_DIVS.length);
		topSongTxt = makeUIText(594, 11, 250, 'No song loaded', 13, FlxColor.YELLOW);
		topSongTxt.wordWrap = false;
		btnSave = makeBtn(850, 6, 94, 26, 'Save', saveKeys, 12);

		makeBtn(950, 6, 102, 26, 'Export .lua', exportLua);
		makeBtn(1058, 6, 92, 26, 'Copy Lua', copyLua);
		makeBtn(1156, 6, 56, 26, 'Help', showHelp);
		makeBtn(1218, 6, 54, 26, 'Exit', requestExit);

		makeUISprite(INSP_X, INSP_Y, INSP_W, INSP_H, 0xFF1F1F1F).alpha = 0.93;
		makeUIText(INSP_X + 10, INSP_Y + 6, 300, 'INSPECTOR', 13, FlxColor.YELLOW);

		btnAddPos = makeBtn(INSP_X + 10, INSP_Y + 26, 73, 22, '+Pos (1)', () -> addAtPlayhead(0), 10);
		btnAddZoom = makeBtn(INSP_X + 86, INSP_Y + 26, 73, 22, '+Zoom (2)', () -> addAtPlayhead(1), 10);
		btnAddAngle = makeBtn(INSP_X + 162, INSP_Y + 26, 73, 22, '+Angl (3)', () -> addAtPlayhead(2), 10);
		btnAddSec = makeBtn(INSP_X + 238, INSP_Y + 26, 73, 22, 'Sec (4)', () -> addAtPlayhead(3), 10);

		makeUIText(INSP_X + 10, INSP_Y + 54, 300, 'Target / Line:', 11, 0xFFAAAAAA);
		btnTargetAuto = makeBtn(INSP_X + 10, INSP_Y + 70, 54, 22, 'Chart', () -> setTargetMode(TM_AUTO));
		btnTargetXY = makeBtn(INSP_X + 68, INSP_Y + 70, 40, 22, 'XY', () -> setTargetMode(TM_XY));
		makeBtn(INSP_X + 114, INSP_Y + 70, 24, 22, '<', () -> cycleTargetActor(-1));
		btnTargetActor = makeBtn(INSP_X + 142, INSP_Y + 70, 140, 22, '-', () -> {
			if (actors.length > 0) setTargetMode(pickerActorIdx);
		}, 10);
		makeBtn(INSP_X + 286, INSP_Y + 70, 24, 22, '>', () -> cycleTargetActor(1));

		var c1 = INSP_X + 10;
		var c2 = INSP_X + 166;
		kfBox(c1, INSP_Y + 98, 'Time (ms)', -1, k -> k.time, () -> songPos, (k, v) -> {
			k.time = FlxMath.bound(v, 0, songLen);
			sortKeyframes();
		}, 25, 1);
		kfBox(c2, INSP_Y + 98, 'Duration (ms)', -1, k -> k.dur, () -> 500.0, (k, v) -> k.dur = Math.max(0, v), 25, 1);
		kfBox(c1, INSP_Y + 138, 'Pos / Offset X', 0, k -> k.x, () -> liveX, (k, v) -> {
			k.x = v;
			if (k.targetMode == TM_AUTO) k.targetMode = TM_XY;
		}, 10, 1);
		kfBox(c2, INSP_Y + 138, 'Pos / Offset Y', 0, k -> k.y, () -> liveY, (k, v) -> {
			k.y = v;
			if (k.targetMode == TM_AUTO) k.targetMode = TM_XY;
		}, 10, 1);
		kfBox(c1, INSP_Y + 178, 'Zoom', 1, k -> k.zoom, () -> liveZoom, (k, v) -> k.zoom = FlxMath.bound(v, 0.05, 6.0), 0.05, 3);
		kfBox(c2, INSP_Y + 178, 'Angle', 2, k -> k.angle, () -> liveAngle, (k, v) -> k.angle = v, 1.0, 2);

		makeUIText(INSP_X + 10, INSP_Y + 220, 180, 'Duration (Beats):', 11, 0xFFAAAAAA);
		var beatVals = [0.0, 0.25, 0.5, 1.0, 2.0, 4.0];
		var beatLbls = ['0', '1/4', '1/2', '1', '2', '4'];
		for (i in 0...beatVals.length)
		{
			var bv = beatVals[i];
			makeBtn(INSP_X + 10 + i * 51, INSP_Y + 234, 47, 20, beatLbls[i], () -> {
				editTrack(-1, k -> {
					k.dur = Math.round(getBeatMsAt(k.time) * bv);
					if (bv == 0) k.ease = 'INSTANT';
					else if (k.ease == 'INSTANT') k.ease = 'quadOut';
				});
			}, 10);
		}

		makeUIText(INSP_X + 10, INSP_Y + 258, 240, 'Easing:', 11, 0xFFAAAAAA);
		btnEase = makeBtn(INSP_X + 10, INSP_Y + 274, 232, 22, 'Ease: quadOut v', openEasePopup, 12);
		curveCanvas = new FlxSprite(INSP_X + 250, INSP_Y + 274).makeGraphic(60, 22, 0xFF141414, true);
		curveCanvas.cameras = [camUI];
		curveCanvas.scrollFactor.set();
		curveCanvas.active = false;
		add(curveCanvas);

		makeBtn(INSP_X + 10, INSP_Y + 304, 96, 22, '+ All 3 (N)', () -> {
			addAtPlayhead(0);
			addAtPlayhead(1);
			addAtPlayhead(2);
		});
		makeBtn(INSP_X + 112, INSP_Y + 304, 96, 22, 'Delete (Del)', deleteSelected);
		makeBtn(INSP_X + 214, INSP_Y + 304, 96, 22, 'Clear All', clearKeys);

		tlCanvas = new FlxSprite(0, TL_Y).makeGraphic(TL_W, TL_H, 0xFF1A1A1A, true);
		tlCanvas.cameras = [camUI];
		tlCanvas.scrollFactor.set();
		tlCanvas.active = false;
		add(tlCanvas);

		playheadSpr = makeUISprite(0, TL_Y, 3, TL_H, FlxColor.RED);
		playheadSpr.visible = false;

		makeUIText(6, TL_Y + 4, TRACK_LEFT - 8, 'TIME', 10, 0xFF999999);
		makeUIText(6, TL_Y + SEC_Y + 2, TRACK_LEFT - 8, 'SECTION', 10, 0xFF999999);
		var trackNames = ['1: POS +', '2: ZOOM +', '3: ANGL +', '4: SEC CAM'];
		for (i in 0...4)
			makeUIText(6, TL_Y + TRACK_Y[i] + Std.int((trH(i) - 14) / 2), TRACK_LEFT - 8, trackNames[i], i == 3 ? 11 : 12, TRACK_COLORS[i]);
		makeUIText(6, TL_Y + NOTE_ROW_Y + 3, TRACK_LEFT - 8, 'NOTES', 10, 0xFF999999);

		for (i in 0...32)
		{
			var rt = makeUIText(0, 0, 80, '', 10, 0xFFBBBBBB);
			rt.visible = false;
			rulerTexts.push(rt);
		}
		for (i in 0...48)
		{
			var bt = makeUIText(0, 0, 140, '', 10);
			bt.visible = false;
			blockTexts.push(bt);
		}

		statusTxt = makeUIText(10, TL_Y - 22, 620, '', 12, FlxColor.YELLOW);
		topTimeTxt = makeUIText(630, TL_Y - 22, 320, '', 12);
		topTimeTxt.alignment = RIGHT;

		drawEaseCurve('quadOut');
		buildEasePopup();

		modalGroup = new FlxGroup();
		add(modalGroup);
		makeUISprite(0, 0, 1280, 720, FlxColor.BLACK, modalGroup).alpha = 0.9;
		makeUIText(340, 24, 600, 'SELECT SONG', 20, FlxColor.YELLOW, modalGroup);
		modalInfoTxt = makeUIText(340, 52, 640, '', 12, 0xFFAAAAAA, modalGroup);
		for (i in 0...22)
			modalRowTexts.push(makeUIText(340, 82 + i * 26, 620, '', 15, FlxColor.WHITE, modalGroup));
		modalGroup.visible = false;

		buildDialog();
	}

	function buildEasePopup()
	{
		easeGroup = new FlxGroup();
		add(easeGroup);

		var cw = 74;
		var ch = 22;
		var lw = 62;
		var pw = 8 + lw + 3 * (cw + 3) + 8;
		var ph = 8 + 18 + 11 * (ch + 3) + 8;
		var px = INSP_X - pw - 4;
		var py = INSP_Y + 6;

		makeUISprite(px - 1, py - 1, pw + 2, ph + 2, 0xFF666666, easeGroup);
		makeUISprite(px, py, pw, ph, 0xFF1F1F1F, easeGroup);
		makeUIText(px + 8, py + 5, pw - 16, 'EASING (ESC = close)', 11, FlxColor.YELLOW, easeGroup);

		var fams = ['quad', 'cube', 'quart', 'quint', 'sine', 'circ', 'expo', 'back', 'elastic', 'bounce'];
		var suffix = ['In', 'Out', 'InOut'];
		var x0 = px + 8 + lw;
		var y0 = py + 26;

		makeUIText(px + 8, y0 + 5, lw, 'basic', 10, 0xFFAAAAAA, easeGroup);
		var basics = ['linear', 'INSTANT', 'smoothStepInOut'];
		var basicLbl = ['linear', 'instant', 'smooth'];
		for (i in 0...3)
			makePopBtn(x0 + i * (cw + 3), y0, cw, ch, basicLbl[i], basics[i]);

		for (r in 0...fams.length)
		{
			var yy = y0 + (r + 1) * (ch + 3);
			makeUIText(px + 8, yy + 5, lw, fams[r], 10, 0xFFAAAAAA, easeGroup);
			for (c in 0...3)
				makePopBtn(x0 + c * (cw + 3), yy, cw, ch, suffix[c], fams[r] + suffix[c]);
		}

		easeGroup.visible = false;
	}

	function makePopBtn(x:Float, y:Float, w:Int, h:Int, text:String, ename:String)
	{
		var bg = makeUISprite(x, y, w, h, FlxColor.WHITE, easeGroup);
		bg.color = BTN_BASE;
		var lbl = makeUIText(x, y + Math.floor((h - 11) / 2) - 1, w, text, 11, FlxColor.WHITE, easeGroup);
		lbl.alignment = CENTER;
		var b = new EditorBtn(x, y, w, h, bg, lbl, () -> pickEase(ename));
		b.tag = ename;
		easeBtns.push(b);
	}

	function openEasePopup()
	{
		if (curSongName == null) return;
		easeGroup.visible = true;
		popHover = '';
	}

	function closeEasePopup()
	{
		easeGroup.visible = false;
		drawEaseCurve(selected != null ? selected.ease : 'quadOut');
	}

	function pickEase(ename:String)
	{
		editTrack(-1, k -> k.ease = ename);
		closeEasePopup();
	}

	function updateEasePopup(mx:Float, my:Float)
	{
		if (FlxG.keys.justPressed.ESCAPE)
		{
			closeEasePopup();
			return;
		}

		var hit:EditorBtn = null;
		var hovered = '';
		for (b in easeBtns)
		{
			var hover = mx >= b.x && mx < b.x + b.w && my >= b.y && my < b.y + b.h;
			if (hover)
			{
				hit = b;
				hovered = b.tag;
			}
			b.bg.color = hover ? BTN_HOVER : ((selected != null && selected.ease == b.tag) ? BTN_ACTIVE : BTN_BASE);
		}

		if (hovered != popHover)
		{
			popHover = hovered;
			drawEaseCurve(hovered != '' ? hovered : (selected != null ? selected.ease : 'quadOut'));
		}

		if (FlxG.mouse.justPressed)
		{
			if (hit != null) hit.onClick();
			else closeEasePopup();
		}
	}

	function drawEaseCurve(easeName:String)
	{
		var bm = curveCanvas.pixels;
		fill(bm, 0, 0, 60, 22, 0xFF141414);
		for (px in 0...60)
		{
			var py = Std.int(FlxMath.bound(19 - evalEase(easeName, px / 59.0) * 16, 1, 20));
			fill(bm, px, py, 2, 2, FlxColor.YELLOW);
		}
		curveCanvas.dirty = true;
	}

	static function getWeekDiffs(wk:WeekData):Array<String>
	{
		if (wk != null && wk.difficulties != null && wk.difficulties.trim() != '')
		{
			var out = [for (p in wk.difficulties.split(',')) if (p.trim() != '') p.trim()];
			if (out.length > 0) return out;
		}
		return ['easy', 'normal', 'hard'];
	}

	function scanWeekSongs()
	{
		songEntries = [];
		var seen = new Map<String, Bool>();
		try
		{
			WeekData.reloadWeekFiles(false);
			for (wName in WeekData.weeksList)
			{
				var wk = WeekData.weeksLoaded.get(wName);
				if (wk == null) continue;
				WeekData.setDirectoryFromWeek(wk);
				var modDir = Mods.currentModDirectory != null ? Mods.currentModDirectory : '';
				var diffs = getWeekDiffs(wk);
				for (s in wk.songs)
				{
					var sName = Std.string(s[0]);
					var key = '$modDir:${sName.toLowerCase()}';
					if (seen.exists(key)) continue;
					seen.set(key, true);
					songEntries.push({name: sName, mod: modDir, diffs: diffs});
				}
			}
		}
		catch (_:Dynamic) {}
	}

	function openSongModal()
	{
		pausePlayback();
		if (activeNumBox != null) endBoxEdit(false);
		if (songEntries.length == 0) scanWeekSongs();
		modalGroup.visible = true;
		modalScroll = 0;
		refreshSongModal();
	}

	function closeSongModal()
	{
		modalGroup.visible = false;
	}

	function refreshSongModal()
	{
		modalInfoTxt.text = songEntries.length == 0
			? 'No songs found in weeks/'
			: 'Wheel to scroll (${songEntries.length} songs)' + (curSongName != null ? ' | ESC to cancel' : '');
		for (i in 0...modalRowTexts.length)
		{
			var idx = modalScroll + i;
			var rt = modalRowTexts[i];
			rt.visible = idx < songEntries.length;
			if (rt.visible)
			{
				var item = songEntries[idx];
				rt.text = item.mod != '' ? '${item.name}  [${item.mod}]' : item.name;
			}
		}
	}

	function updateSongModal(mx:Float, my:Float)
	{
		if (FlxG.mouse.wheel != 0)
		{
			var maxS = Std.int(Math.max(0, songEntries.length - modalRowTexts.length));
			modalScroll = Std.int(FlxMath.bound(modalScroll - FlxG.mouse.wheel, 0, maxS));
			refreshSongModal();
		}
		for (i in 0...modalRowTexts.length)
		{
			var idx = modalScroll + i;
			if (idx >= songEntries.length) continue;
			var rt = modalRowTexts[i];
			var hover = mx >= rt.x && mx <= rt.x + rt.width && my >= rt.y && my <= rt.y + 24;
			rt.color = hover ? FlxColor.YELLOW : FlxColor.WHITE;
			if (hover && FlxG.mouse.justPressed)
			{
				var entry = songEntries[idx];
				var runLoad = () -> {
					closeSongModal();
					availableDiffs = entry.diffs.copy();
					diffIdx = availableDiffs.indexOf('normal');
					if (diffIdx < 0) diffIdx = 0;
					curDiff = availableDiffs[diffIdx];
					loadSongAndStage(entry.name, entry.mod, curDiff);
				};
				if (entry.name == curSongName && entry.mod == curModDir) runLoad();
				else guardUnsaved(runLoad);
				return;
			}
		}
		if (FlxG.keys.justPressed.ESCAPE)
		{
			if (curSongName != null) closeSongModal();
			else exitToMenu();
		}
	}

	function cycleDifficulty()
	{
		if (curSongName == null || availableDiffs.length <= 1) return;
		diffIdx = (diffIdx + 1) % availableDiffs.length;
		curDiff = availableDiffs[diffIdx];
		loadSongAndStage(curSongName, curModDir, curDiff);
	}

	function loadSongAndStage(sName:String, modDir:String, diff:String)
	{
		pausePlayback();
		var sameSong = curSongName == sName && curModDir == modDir;
		cleanupAudio();
		clearSceneObjects();
		if (!sameSong && curSongName != null)
			clearLoadedSongAssets();

		Mods.currentModDirectory = modDir;
		curSongName = sName;
		curModDir = modDir;
		curDiff = diff;
		songPos = 0;
		Conductor.songPosition = 0;

		var folder = Paths.formatToSongPath(sName);
		var jsonName = (diff.toLowerCase() == 'normal' || diff == '') ? folder : '$folder-${Paths.formatToSongPath(diff)}';

		songData = null;
		try songData = Song.getChart(jsonName, folder) catch (_:Dynamic) {}
		if (songData == null)
			try songData = Song.getChart(folder, folder) catch (_:Dynamic) {}

		if (songData == null)
		{
			songData = {
				song: sName,
				bpm: 120.0,
				speed: 1.0,
				offset: 0,
				notes: [],
				events: [],
				stage: 'stage',
				player1: 'bf',
				player2: 'dad',
				gfVersion: 'gf',
				needsVoices: true,
				format: 'psych_v1'
			};
			notify('Chart JSON not found, using 120 BPM fallback');
		}

		try StageData.loadDirectory(songData) catch (_:Dynamic) {}

		Conductor.bpm = songData.bpm > 0 ? songData.bpm : 120.0;
		try Conductor.mapBPMChanges(songData) catch (_:Dynamic) {}

		stageName = (songData.stage != null && songData.stage != '') ? songData.stage : 'stage';

		buildStageAndActors();
		loadSongAudio(sName);
		parseChartSectionsAndNotes();
		syncNoteCursor();

		if (sameSong)
		{
			selected = null;
			kfVer++;
		}
		else
			loadKeys();

		pickerActorIdx = Std.int(FlxMath.bound(pickerActorIdx, 0, Math.max(0, actors.length - 1)));
		evalCamAt(0);
		freeCamX = liveX;
		freeCamY = liveY;
		freeCamZoom = 0.5;
		tlScrollMs = -200;
		clampTl();

		btnDiff.label.text = 'Diff: ' + curDiff.toUpperCase();
		topSongTxt.text = '$curSongName [$stageName]';
		undoStack = [];
		redoStack = [];
		notify('$curSongName | Lines: ${actors.length} | Voices: ${voxNames.length > 0 ? voxNames.join(", ") : "none"}');
	}

	function eachSound(fn:FlxSound->Void)
	{
		if (inst != null) fn(inst);
		for (v in vox) fn(v);
	}

	function makeSound(asset:Dynamic):FlxSound
	{
		var s = new FlxSound().loadEmbedded(asset);
		s.volume = 0.8;
		FlxG.sound.list.add(s);
		return s;
	}

	function loadVoice(song:String, postfix:String):FlxSound
	{
		try
		{
			var asset = Paths.voices(song, postfix);
			if (asset != null) return makeSound(asset);
		}
		catch (_:Dynamic) {}
		return null;
	}

	function vocalName(c:Character, def:String):String
		return (c != null && c.vocalsFile != null && c.vocalsFile != '') ? c.vocalsFile : def;

	function loadExtraVoices(song:String, used:Array<String>)
	{
		#if sys
		var folder = Paths.formatToSongPath(song);
		var dirs = ['mods/songs/$folder', 'assets/songs/$folder'];
		if (curModDir != '') dirs.push('mods/$curModDir/songs/$folder');
		#if MODS_ALLOWED
		dirs.push(Paths.modFolders('songs/$folder'));
		#end

		for (dir in dirs)
		{
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
			for (f in FileSystem.readDirectory(dir))
			{
				var low = f.toLowerCase();
				if (!low.startsWith('voices-') || !low.endsWith('.ogg')) continue;
				var pf = f.substring(7, f.length - 4);
				if (used.contains(pf.toLowerCase())) continue;
				used.push(pf.toLowerCase());
				var s = loadVoice(song, pf);
				if (s != null)
				{
					vox.push(s);
					voxNames.push(pf);
				}
			}
		}
		#end
	}

	function loadSongAudio(sName:String)
	{
		try
		{
			var instAsset = Paths.inst(sName);
			if (instAsset != null) inst = makeSound(instAsset);
		}
		catch (_:Dynamic)
		{
			inst = null;
		}

		if (songData.needsVoices != false)
		{
			var used:Array<String> = [];

			function tryAddVoice(suffix:String, fallbackMain:Bool)
			{
				if (suffix == null) return;
				var tr = suffix.trim();
				if (tr == '-' || tr.toLowerCase() == 'none') return;

				var key = tr.length > 0 ? tr.toLowerCase() : '__main__';
				if (used.contains(key)) return;

				var s = tr.length > 0 ? loadVoice(sName, tr) : loadVoice(sName, null);
				if (s == null && fallbackMain && tr.length > 0 && !used.contains('__main__'))
				{
					s = loadVoice(sName, null);
					if (s != null)
					{
						used.push('__main__');
						vox.push(s);
						voxNames.push('Voices');
					}
					return;
				}
				if (s != null)
				{
					used.push(key);
					vox.push(s);
					voxNames.push(tr.length > 0 ? tr : 'Voices');
				}
			}

			for (a in actors)
			{
				if (a.vocalsSuffix != null)
					tryAddVoice(a.vocalsSuffix, a.lineID == 1);
				else if (a.lineID == 1)
					tryAddVoice(vocalName(a.char, 'Player'), true);
				else if (a.lineID == 0)
					tryAddVoice(vocalName(a.char, 'Opponent'), false);
				else if (a.char != null && a.char.vocalsFile != null && a.char.vocalsFile != '')
					tryAddVoice(a.char.vocalsFile, false);
			}
			loadExtraVoices(sName, used);
		}

		songLen = (inst != null && inst.length > 0) ? inst.length : 120000;
	}

	function cleanupAudio()
	{
		eachSound(s -> {
			s.stop();
			FlxG.sound.list.remove(s, true);
			s.destroy();
		});
		inst = null;
		vox = [];
		voxNames = [];
	}

	function parseChartSectionsAndNotes()
	{
		secTimes = [];
		secTargetWho = [];
		beatTimes = [];
		chartNotes = [];

		var curBpm = songData.bpm > 0 ? songData.bpm : 120.0;
		var t = 0.0;
		var rawNotes = songData.notes != null ? songData.notes : [];
		var isPsychV1 = songData.format != null && songData.format.startsWith('psych_v1');

		for (sec in rawNotes)
		{
			if (sec == null) continue;

			if (sec.changeBPM == true && sec.bpm > 0)
				curBpm = sec.bpm;

			var sBeats:Null<Float> = sec.sectionBeats;
			if (sBeats == null || sBeats <= 0) sBeats = 4.0;
			var beatMs = 60000.0 / curBpm;

			var gfSec = sec.gfSection == true;
			var must = sec.mustHitSection != false;
			var targetIdx = -1;

			if (sec.cameraTarget != null)
				targetIdx = actorByLine(sec.cameraTarget);
			if (targetIdx < 0)
			{
				if (gfSec && gfActorIdx >= 0) targetIdx = gfActorIdx;
				else targetIdx = must ? playerActorIdx : oppActorIdx;
			}
			if (targetIdx < 0 || targetIdx >= actors.length) targetIdx = 0;

			secTimes.push(t);
			secTargetWho.push(targetIdx);

			if (sec.sectionNotes != null)
			{
				for (n in sec.sectionNotes)
				{
					var arr:Array<Dynamic> = cast n;
					if (arr == null || arr.length < 2) continue;

					var nTime = Std.parseFloat(Std.string(arr[0]));
					var nData = Std.int(Std.parseFloat(Std.string(arr[1])));
					var nLen = arr.length > 2 && arr[2] != null ? Std.parseFloat(Std.string(arr[2])) : 0.0;
					if (Math.isNaN(nTime) || nData < 0) continue;

					var nType = '';
					var rawType:Dynamic = arr.length > 3 ? arr[3] : null;
					if (Std.isOfType(rawType, String)) nType = rawType;
					else if (rawType != null)
					{
						var ti = Std.int(Std.parseFloat(Std.string(rawType)));
						if (ti > 0 && ti < NOTE_TYPES.length) nType = NOTE_TYPES[ti];
					}
					var tLow = nType.toLowerCase();

					var who:Int;
					if (nData >= 8)
					{
						who = actorByLine(Std.int(nData / 4));
						if (who < 0) who = oppActorIdx;
					}
					else
					{
						var gottaHit = isPsychV1 ? (nData < 4) : (nData > 3 ? !must : must);
						var isGfNote = tLow.startsWith('gf')
							|| (gfSec && (isPsychV1 ? ((must && nData < 4) || (!must && nData >= 4)) : (nData < 4)));
						if (isGfNote && gfActorIdx >= 0) who = gfActorIdx;
						else who = gottaHit ? playerActorIdx : oppActorIdx;
					}

					if (tLow == 'hurt note' && who == playerActorIdx) continue;
					if (who < 0 || who >= actors.length) continue;

					chartNotes.push({
						t: nTime,
						who: who,
						dir: nData % 4,
						len: Math.isNaN(nLen) ? 0.0 : nLen,
						alt: tLow == 'alt animation' || (sec.altAnim == true && !gfSec),
						kind: tLow == 'no animation' ? 1 : (tLow == 'hey!' ? 2 : 0)
					});
				}
			}

			for (b in 0...Std.int(Math.ceil(sBeats)))
				beatTimes.push(t + b * beatMs);
			t += sBeats * beatMs;
		}

		chartNotes.sort((a, b) -> a.t < b.t ? -1 : (a.t > b.t ? 1 : 0));

		var tailBeatMs = 60000.0 / curBpm;
		while (t < songLen + 2000 || beatTimes.length == 0)
		{
			beatTimes.push(t);
			t += tailBeatMs;
		}

		autoCacheDirty = true;
		lastEvalT = -1e12;
		findSecBounds();
		secVirtVer = -1;
		effVer = -1;
	}

	function clearSceneObjects()
	{
		for (g in [stageGroup, charGroup, markerGroup])
		{
			for (m in g.members)
				if (m != null) m.destroy();
			g.clear();
		}
		actors = [];
		oppActorIdx = 0;
		playerActorIdx = 1;
		gfActorIdx = -1;
	}

	function clearLoadedSongAssets()
	{
		Paths.freeGraphicsFromMemory();
		var oldSounds:Array<String> = [];
		for (key in Paths.currentTrackedSounds.keys())
			if (!Paths.dumpExclusions.contains(key))
				oldSounds.push(key);
		for (key in oldSounds)
		{
			var snd = Paths.currentTrackedSounds.get(key);
			Paths.currentTrackedSounds.remove(key);
			if (snd != null) MemoryManager.disposeSound(snd, key);
		}
		MemoryManager.collect(true);
	}

	static function slotOf(t:String):Int
	{
		if (t == 'bf' || t.indexOf('boyfriend') >= 0) return 0;
		if (t == 'dad' || t.indexOf('opponent') >= 0) return 1;
		if (t == 'gf' || t.indexOf('girlfriend') >= 0 || t.indexOf('gfgroup') >= 0) return 2;
		return -1;
	}

	function buildStageAndActors()
	{
		stageData = null;
		try stageData = StageData.getStageFile(stageName) catch (_:Dynamic) {}

		defaultCamZoom = stageData != null ? stageData.defaultZoom : 0.9;
		camSpeed = (stageData != null && stageData.camera_speed != null) ? stageData.camera_speed : 1.0;

		var bfPos = toPair(stageData != null ? stageData.boyfriend : null, 770, 100);
		var dadPos = toPair(stageData != null ? stageData.opponent : null, 100, 100);
		var gfPos = toPair(stageData != null ? stageData.girlfriend : null, 400, 130);

		var bfOff = toPair(stageData != null ? stageData.camera_boyfriend : null, 0, 0);
		var dadOff = toPair(stageData != null ? stageData.camera_opponent : null, 0, 0);
		var gfOff = toPair(stageData != null ? stageData.camera_girlfriend : null, 0, 0);

		var hideGF = stageData != null && stageData.hide_girlfriend == true;
		var p1Name = (songData.player1 != null && songData.player1 != '') ? songData.player1 : 'bf';
		var p2Name = (songData.player2 != null && songData.player2 != '') ? songData.player2 : 'dad';
		var gfName = (songData.gfVersion != null && songData.gfVersion != '') ? songData.gfVersion : 'gf';

		var lines:Array<StrumLineData> = (songData.strumLines != null && songData.strumLines.length >= 2)
			? songData.strumLines
			: [
				{characters: [p2Name], type: 0, visible: true, strumScale: 1},
				{characters: [p1Name], type: 1, visible: true, strumScale: 1}
			];

		var hasGfInLines = false;
		for (i in 0...lines.length)
		{
			var ld = lines[i];
			var defChar = i == 0 ? p2Name : (i == 1 ? p1Name : gfName);
			var cName = (ld.characters != null && ld.characters.length > 0 && ld.characters[0] != null && ld.characters[0] != '') ? ld.characters[0] : defChar;
			var a = new CamActor(actors.length, i, ld.type, cName);
			var colIdx = i % ACTOR_COLORS.length;
			a.color = ACTOR_COLORS[colIdx];
			a.secColor = ACTOR_SEC_COLORS[colIdx];
			a.vocalsSuffix = ld.vocalsSuffix;

			var co = toPair(ld.cameraOffset, 0, 0);
			a.camOffX = co[0];
			a.camOffY = co[1];

			if (i == 0)
			{
				a.shortTag = 'DAD';
				a.label = 'L1: $cName';
				a.luaWho = 'dad';
				a.stageOffX = dadOff[0];
				a.stageOffY = dadOff[1];
				oppActorIdx = a.id;
			}
			else if (i == 1)
			{
				a.shortTag = 'BF';
				a.label = 'L2: $cName';
				a.luaWho = 'boyfriend';
				a.stageOffX = bfOff[0];
				a.stageOffY = bfOff[1];
				playerActorIdx = a.id;
			}
			else
			{
				a.shortTag = 'L${i + 1}';
				a.label = 'L${i + 1}: $cName';
				a.luaWho = null;
				if (ld.type == 1) { a.stageOffX = bfOff[0]; a.stageOffY = bfOff[1]; }
				else if (ld.type == 0) { a.stageOffX = dadOff[0]; a.stageOffY = dadOff[1]; }
				else { a.stageOffX = gfOff[0]; a.stageOffY = gfOff[1]; }

				if (cName == gfName)
				{
					hasGfInLines = true;
					gfActorIdx = a.id;
				}
			}
			actors.push(a);
		}

		if (actors[0].charName.startsWith('gf'))
		{
			dadPos = gfPos.copy();
			hideGF = true;
		}

		if (!hideGF && !hasGfInLines && gfName != '')
		{
			var ga = new CamActor(actors.length, -1, 2, gfName);
			ga.shortTag = 'GF';
			ga.label = 'GF: $gfName';
			ga.luaWho = 'gf';
			ga.color = ACTOR_COLORS[2];
			ga.secColor = ACTOR_SEC_COLORS[2];
			ga.stageOffX = gfOff[0];
			ga.stageOffY = gfOff[1];
			gfActorIdx = ga.id;
			actors.push(ga);
		}

		function basePosFor(a:CamActor):Array<Float>
		{
			if (a.lineID == 1) return bfPos;
			if (a.lineID == 0) return dadPos;
			if (a.lineID == -1 || a.id == gfActorIdx) return gfPos;
			var extraIdx = a.lineID - 2;
			if (a.type == 1) return [bfPos[0] + (extraIdx + 1) * 140, bfPos[1]];
			if (a.type == 0) return [dadPos[0] - (extraIdx + 1) * 140, dadPos[1]];
			return [gfPos[0] + extraIdx * 160, gfPos[1]];
		}

		var spawned = [for (_ in actors) false];
		function spawnActor(idx:Int, grp:FlxGroup, hidden:Bool = false)
		{
			if (idx < 0 || idx >= actors.length || spawned[idx]) return;
			spawned[idx] = true;
			var a = actors[idx];
			var bp = basePosFor(a);
			try
			{
				var c = new Character(0, 0, a.charName, a.type == 1);
				c.x = bp[0] + c.positionArray[0];
				c.y = bp[1] + c.positionArray[1];
				c.cameras = [camGame];
				c.visible = !hidden;
				grp.add(c);
				a.char = c;
			}
			catch (_:Dynamic)
			{
				notify('Failed to load: ${a.charName}');
			}
		}

		var objs:Array<Dynamic> = stageData != null ? stageData.objects : null;
		if (objs != null)
		{
			for (obj in objs)
			{
				var t = obj.type != null ? Std.string(obj.type).toLowerCase() : 'sprite';
				var sl = slotOf(t);
				if (sl == 0) spawnActor(playerActorIdx, stageGroup);
				else if (sl == 1) spawnActor(oppActorIdx, stageGroup);
				else if (sl == 2) spawnActor(gfActorIdx, stageGroup, hideGF);
				else spawnStageSprite(obj, t);
			}
		}

		if (gfActorIdx >= 0) spawnActor(gfActorIdx, charGroup, hideGF);
		for (i in 2...actors.length)
			if (i != gfActorIdx) spawnActor(i, charGroup);
		spawnActor(oppActorIdx, charGroup);
		spawnActor(playerActorIdx, charGroup);

		for (a in actors)
			a.marker = makeCrossMarker(a.color);

		recalcCharAnchors();
	}

	function spawnStageSprite(o:Dynamic, type:String)
	{
		try
		{
			var s = new FlxSprite(o.x != null ? o.x : 0, o.y != null ? o.y : 0);
			var img = o.image != null ? Std.string(o.image) : '';
			var sc = toPair(o.scale, 1.0, 1.0);
			var anims:Array<Dynamic> = o.animations;

			if (type == 'square')
			{
				s.makeGraphic(Std.int(Math.max(1, sc[0])), Std.int(Math.max(1, sc[1])), CoolUtil.colorFromString(o.color != null ? Std.string(o.color) : 'FFFFFF'));
			}
			else if (img == '')
			{
				s.destroy();
				return;
			}
			else if (type.indexOf('anim') >= 0 || (anims != null && anims.length > 0))
			{
				s.frames = Paths.getSparrowAtlas(img);
				if (s.frames == null)
				{
					s.destroy();
					return;
				}
				if (anims != null && anims.length > 0)
				{
					for (an in anims)
					{
						var aName = an.name != null ? Std.string(an.name) : 'idle';
						var aPref = an.prefix != null ? Std.string(an.prefix) : aName;
						var fps = an.fps != null ? Std.int(an.fps) : 24;
						var loop = an.loop != false;
						var indices:Array<Dynamic> = an.indices;
						if (indices != null && indices.length > 0)
							s.animation.addByIndices(aName, aPref, [for (v in indices) Std.int(v)], '', fps, loop);
						else
							s.animation.addByPrefix(aName, aPref, fps, loop);
					}
					var first = o.firstAnimation != null ? Std.string(o.firstAnimation) : (anims[0].name != null ? Std.string(anims[0].name) : 'idle');
					s.animation.play(first, true);
				}
				s.scale.set(sc[0], sc[1]);
				s.updateHitbox();
			}
			else
			{
				var gr = Paths.image(img);
				if (gr == null)
				{
					s.destroy();
					return;
				}
				s.loadGraphic(gr);
				s.scale.set(sc[0], sc[1]);
				s.updateHitbox();
			}

			var scr = toPair(o.scroll, 1.0, 1.0);
			s.scrollFactor.set(scr[0], scr[1]);
			if (o.alpha != null) s.alpha = o.alpha;
			if (o.angle != null) s.angle = o.angle;
			s.flipX = o.flipX == true;
			s.flipY = o.flipY == true;
			s.antialiasing = o.antialiasing != false;
			if (type != 'square' && o.color != null)
				s.color = CoolUtil.colorFromString(Std.string(o.color));

			s.cameras = [camGame];
			stageGroup.add(s);
		}
		catch (_:Dynamic) {}
	}

	function recalcCharAnchors()
	{
		autoCacheDirty = true;
		lastEvalT = -1e12;
		for (a in actors)
		{
			if (a.char != null)
			{
				var mp = a.char.getMidpoint();
				var cp = a.char.cameraPosition;
				if (a.type == 1)
				{
					a.anchorX = mp.x - 100 - cp[0] + a.stageOffX + a.camOffX;
					a.anchorY = mp.y - 100 + cp[1] + a.stageOffY + a.camOffY;
				}
				else if (a.type == 0)
				{
					a.anchorX = mp.x + 150 + cp[0] + a.stageOffX + a.camOffX;
					a.anchorY = mp.y - 100 + cp[1] + a.stageOffY + a.camOffY;
				}
				else
				{
					a.anchorX = mp.x + cp[0] + a.stageOffX + a.camOffX;
					a.anchorY = mp.y + cp[1] + a.stageOffY + a.camOffY;
				}
				mp.put();
			}
			else
			{
				a.anchorX = 640 + a.camOffX;
				a.anchorY = 360 + a.camOffY;
			}

			if (a.marker != null)
				a.marker.setPosition(a.anchorX - 14, a.anchorY - 14);
		}
	}

	public static function evalEase(name:String, t:Float):Float
	{
		if (t <= 0) return 0;
		if (t >= 1 || name == 'INSTANT') return 1;
		#if LUA_ALLOWED
		return LuaUtils.getTweenEaseByString(name)(t);
		#else
		return t;
		#end
	}

	function kfProgress(k:CamKeyframe, t:Float):Float
	{
		if (k.dur <= 0 || k.ease == 'INSTANT') return t >= k.time ? 1.0 : 0.0;
		return evalEase(k.ease, (t - k.time) / k.dur);
	}

	function buildAutoCache()
	{
		autoCacheDirty = false;
		autoStartX = [];
		autoStartY = [];
		var n = secTimes.length;
		if (n == 0) return;

		var a0 = actorAt(secTargetWho[0]);
		var cx = a0 != null ? a0.anchorX : 640.0;
		var cy = a0 != null ? a0.anchorY : 360.0;
		autoStartX.push(cx);
		autoStartY.push(cy);
		for (i in 1...n)
		{
			var prev = actorAt(secTargetWho[i - 1]);
			var tx = prev != null ? prev.anchorX : 640.0;
			var ty = prev != null ? prev.anchorY : 360.0;
			var dec = Math.exp(-2.4 * camSpeed * Math.max(0, secTimes[i] - secTimes[i - 1]) / 1000.0);
			cx = tx + (cx - tx) * dec;
			cy = ty + (cy - ty) * dec;
			autoStartX.push(cx);
			autoStartY.push(cy);
		}
	}

	function findSectionIdx(t:Float):Int
	{
		var lo = 0;
		var hi = secTimes.length - 1;
		while (lo < hi)
		{
			var mid = (lo + hi + 1) >> 1;
			if (secTimes[mid] <= t) lo = mid;
			else hi = mid - 1;
		}
		return lo;
	}

	function autoCam(t:Float):Void
	{
		if (secTimes.length == 0)
		{
			var a0 = actorAt(0);
			_tmpX = a0 != null ? a0.anchorX : 640.0;
			_tmpY = a0 != null ? a0.anchorY : 360.0;
			return;
		}
		if (autoCacheDirty || autoStartX.length != secTimes.length) buildAutoCache();

		var j = findSectionIdx(t);
		var targ = actorAt(secTargetWho[j]);
		var tx = targ != null ? targ.anchorX : 640.0;
		var ty = targ != null ? targ.anchorY : 360.0;
		var dec = Math.exp(-2.4 * camSpeed * Math.max(0, t - secTimes[j]) / 1000.0);
		_tmpX = tx + (autoStartX[j] - tx) * dec;
		_tmpY = ty + (autoStartY[j] - ty) * dec;
	}

	function kfWorldPos(k:CamKeyframe, atTime:Float):Void
	{
		if (k.targetMode == TM_AUTO)
		{
			autoCam(atTime);
			return;
		}
		if (k.targetMode >= 0)
		{
			var a = actorAt(k.targetMode);
			_tmpX = (a != null ? a.anchorX : 640.0) + k.x;
			_tmpY = (a != null ? a.anchorY : 360.0) + k.y;
			return;
		}
		_tmpX = k.x;
		_tmpY = k.y;
	}

	function evalPosBetween(k:CamKeyframe, fromX:Float, fromY:Float, t:Float):Void
	{
		if (k.targetMode == TM_AUTO)
		{
			autoCam(t);
			var nowX = _tmpX;
			var nowY = _tmpY;
			autoCam(k.time);
			var decay = Math.exp(-2.4 * camSpeed * Math.max(0, t - k.time) / 1000.0);
			_tmpX = nowX + (fromX - _tmpX) * decay;
			_tmpY = nowY + (fromY - _tmpY) * decay;
			return;
		}
		kfWorldPos(k, t);
		var p = kfProgress(k, t);
		_tmpX = fromX + (_tmpX - fromX) * p;
		_tmpY = fromY + (_tmpY - fromY) * p;
	}

	function evalScalar(t:Float, init:Float, tr:Int):Float
	{
		var v = init;
		var act:CamKeyframe = null;
		for (k in keyframes)
		{
			if (k.track != tr) continue;
			if (k.time > t) break;
			if (act != null) v += (act.val() - v) * kfProgress(act, k.time);
			act = k;
		}
		return act == null ? init : v + (act.val() - v) * kfProgress(act, t);
	}

	function evalCamAt(t:Float)
	{
		if (t == lastEvalT && kfVer == lastEvalVer) return;
		lastEvalT = t;
		lastEvalVer = kfVer;

		autoCam(0);
		var fx = _tmpX;
		var fy = _tmpY;
		if (effVer != kfVer) buildEffPos();
		var act:CamKeyframe = null;

		for (k in effPos)
		{
			if (k.time > t) break;
			if (act == null) autoCam(k.time);
			else evalPosBetween(act, fx, fy, k.time);
			fx = _tmpX;
			fy = _tmpY;
			act = k;
		}

		if (act == null) autoCam(t);
		else evalPosBetween(act, fx, fy, t);
		liveX = _tmpX;
		liveY = _tmpY;
		liveZoom = Math.max(0.05, evalScalar(t, defaultCamZoom, 1));
		liveAngle = evalScalar(t, 0, 2);
	}

	static function compareKF(a:CamKeyframe, b:CamKeyframe):Int
	{
		if (a.time < b.time) return -1;
		if (a.time > b.time) return 1;
		if (a.track != b.track) return a.track - b.track;
		return a.uid - b.uid;
	}

	function sortKeyframes()
	{
		keyframes.sort(compareKF);
	}

	function addAtPlayhead(tr:Int)
	{
		if (curSongName == null) return;
		if (tr == 3)
		{
			pickSecKey();
			return;
		}
		addKeyAt(isPlaying ? songPos : snapMs(songPos), tr);
	}

	function addKeyAt(t:Float, tr:Int)
	{
		for (existing in keyframes)
		{
			if (existing.track == tr && Math.abs(existing.time - t) < 2.0)
			{
				selectKF(existing);
				kfVer++;
				return;
			}
		}

		pushUndo();
		evalCamAt(t);
		var k = new CamKeyframe(tr);
		k.uid = nextUid++;
		k.time = Math.max(0, t);
		k.dur = Math.round(getBeatMsAt(t));
		k.targetMode = TM_XY;
		k.x = FlxMath.roundDecimal(liveX, 1);
		k.y = FlxMath.roundDecimal(liveY, 1);
		k.zoom = FlxMath.roundDecimal(liveZoom, 3);
		k.angle = FlxMath.roundDecimal(liveAngle, 2);

		keyframes.push(k);
		sortKeyframes();
		selectKF(k);
		markDirty();
	}

	function cycleTargetActor(dir:Int)
	{
		if (actors.length == 0) return;
		pickerActorIdx = FlxMath.wrap(pickerActorIdx + dir, 0, actors.length - 1);
		setTargetMode(pickerActorIdx);
	}

	function setTargetMode(mode:Int)
	{
		if (curSongName == null) return;
		if (selected == null || !isPosTrack(selected.track))
			addAtPlayhead(0);
		if (selected == null) return;

		pushUndo();
		kfWorldPos(selected, selected.time);
		var prevX = _tmpX;
		var prevY = _tmpY;
		selected.targetMode = mode;

		if (mode == TM_AUTO)
		{
			selected.x = 0;
			selected.y = 0;
			selected.dur = 0;
			selected.ease = 'INSTANT';
		}
		else if (mode >= 0)
		{
			pickerActorIdx = mode;
			selected.x = 0;
			selected.y = 0;
			if (selected.ease == 'INSTANT' && selected.dur == 0)
			{
				selected.dur = Math.round(getBeatMsAt(selected.time));
				selected.ease = 'quadOut';
			}
		}
		else
		{
			selected.x = FlxMath.roundDecimal(prevX, 1);
			selected.y = FlxMath.roundDecimal(prevY, 1);
		}
		if (selected.track == 3) keepSec(selected);
		markDirty();
	}

	function deleteSelected()
	{
		if (selected == null) return;
		pushUndo();
		if (selected.track == 3)
		{
			var si = boundaryAt(selected.time);
			keyframes.remove(selected);
			if (si >= 0) hideBoundary(secTimes[si]);
			selected = null;
			markDirty();
			notify('Section key deleted');
			return;
		}
		keyframes.remove(selected);
		selected = null;
		markDirty();
	}

	function clearKeys()
	{
		var now = haxe.Timer.stamp();
		if (keyframes.length > 0 && now - clearConfirmStamp > 3.5)
		{
			clearConfirmStamp = now;
			notify('Click Clear All again to confirm');
			return;
		}
		clearConfirmStamp = -100;
		pushUndo();
		keyframes = [];
		secHidden = [];
		selected = null;
		markDirty();
		notify('Cleared');
	}

	function togglePlayback()
	{
		if (isPlaying) pausePlayback();
		else startPlayback();
	}

	function startPlayback()
	{
		if (curSongName == null) return;
		if (songPos >= songLen - 50) songPos = 0;
		syncNoteCursor();
		eachSound(s -> s.play(true, songPos));
		isPlaying = true;
	}

	function pausePlayback()
	{
		eachSound(s -> s.pause());
		if (isPlaying)
		{
			isPlaying = false;
			resetCharactersIdle();
		}
	}

	function seekTo(ms:Float)
	{
		songPos = FlxMath.bound(ms, 0, songLen);
		Conductor.songPosition = songPos;
		syncNoteCursor();
		if (isPlaying) eachSound(s -> s.play(true, songPos));
		else resetCharactersIdle();
	}

	function syncNoteCursor()
	{
		noteCursor = 0;
		while (noteCursor < chartNotes.length && chartNotes[noteCursor].t < songPos)
			noteCursor++;
		lastBeatHit = Math.floor(getBeatFloatAt(songPos));
		for (a in actors) a.singEndTime = -1;
	}

	function danceChar(c:Character)
	{
		c.holdTimer = 0;
		c.dance();
	}

	function resetCharactersIdle()
	{
		for (a in actors)
		{
			if (a.char != null) danceChar(a.char);
			a.singEndTime = -1;
		}
	}

	function updateCharactersAndBeats(elapsed:Float)
	{
		if (bopZoomOffset != 0)
			bopZoomOffset = Math.abs(bopZoomOffset) < 0.0001 ? 0 : FlxMath.lerp(0, bopZoomOffset, Math.exp(-elapsed * 3.125));
		if (tlUserScrolledCooldown > 0) tlUserScrolledCooldown -= elapsed;
		if (!isPlaying) return;

		var prevPos = songPos;
		songPos += elapsed * 1000.0;
		if (inst != null && inst.playing)
		{
			var drift = inst.time - songPos;
			if (Math.abs(drift) > 65) songPos = inst.time;
			else songPos += drift * 0.15;

			for (v in vox)
				if (v.playing && Math.abs(v.time - inst.time) > 65) v.time = inst.time;
		}
		Conductor.songPosition = songPos;

		var stepMs = getBeatMsAt(songPos) * 0.25;

		while (noteCursor < chartNotes.length && chartNotes[noteCursor].t <= songPos)
		{
			var nt = chartNotes[noteCursor++];
			var a = actorAt(nt.who);
			if (a == null || a.char == null || nt.kind == 1 || songPos - nt.t > 200) continue;

			var anim = SING_DIRS[nt.dir];
			var endMs = nt.t + nt.len + stepMs * 1.1 * a.char.singDuration;
			if (nt.kind == 2 && a.char.animation.exists('hey'))
			{
				anim = 'hey';
				endMs = nt.t + 600;
			}
			else if (nt.alt && a.char.animation.exists(anim + '-alt')) anim += '-alt';
			a.char.playAnim(anim, true);
			a.char.holdTimer = 0;
			a.singEndTime = Math.max(a.singEndTime, endMs);
		}

		for (a in actors)
		{
			if (a.char != null && a.singEndTime >= 0 && songPos >= a.singEndTime)
			{
				a.singEndTime = -1;
				danceChar(a.char);
			}
		}

		var curB = Math.floor(getBeatFloatAt(songPos));
		if (curB != lastBeatHit)
		{
			lastBeatHit = curB;
			if (enableBeatBop && curB >= 0 && curB % 4 == 0) bopZoomOffset += 0.015;

			for (a in actors)
			{
				if (a.char != null && a.singEndTime < 0 && curB % Std.int(Math.max(1, a.char.danceEveryNumBeats)) == 0)
					danceChar(a.char);
			}
		}

		if (songPos >= songLen)
		{
			songPos = songLen;
			pausePlayback();
		}

		if (tlUserScrolledCooldown <= 0)
		{
			var prevX = msToTimelineX(prevPos);
			var curX = msToTimelineX(songPos);
			if (prevX <= TL_W - 24 && curX > TL_W - 24)
			{
				tlScrollMs = songPos - (TL_W - TRACK_LEFT) * 0.1 / tlZoomPxPerMs;
				clampTl();
			}
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		FlxG.mouse.getScreenPosition(camUI, uiMouse);
		var mx = uiMouse.x;
		var my = uiMouse.y;

		if (statusTimer > 0)
		{
			statusTimer -= elapsed;
			if (statusTimer <= 0) statusTxt.text = '';
		}

		if (dlgGroup.visible)
		{
			updateDialog(mx, my);
			prevUiX = mx;
			prevUiY = my;
			return;
		}

		if (modalGroup.visible)
		{
			updateSongModal(mx, my);
			prevUiX = mx;
			prevUiY = my;
			return;
		}

		var wasTyping = activeNumBox != null;
		typeInBox();
		if (!wasTyping && activeNumBox == null && !easeGroup.visible) handleHotkeys();

		var clickedUI = false;
		if (easeGroup.visible)
		{
			updateEasePopup(mx, my);
			clickedUI = true;
		}
		else if (!hideUIInFull)
		{
			clickedUI = btnsInput(mx, my);
			if (modalGroup.visible)
			{
				prevUiX = mx;
				prevUiY = my;
				return;
			}
			clickedUI = boxesInput(mx, my) || clickedUI;
		}

		updateCharactersAndBeats(elapsed);

		if (!clickedUI && !hideUIInFull)
		{
			timelineInput(mx, my);
			viewportInput(mx, my, elapsed);
		}

		evalCamAt(songPos);
		applyView();
		if (!hideUIInFull)
		{
			if (tlNeedsRedraw()) drawTimeline();
			updatePlayhead();

			uiTextClock += elapsed;
			if (uiTextClock >= 0.05 || FlxG.mouse.justPressed || FlxG.keys.justPressed.ANY)
			{
				uiTextClock = 0;
				syncUI();
			}
		}

		prevUiX = mx;
		prevUiY = my;
	}

	function handleHotkeys()
	{
		var k = FlxG.keys;
		if (k.pressed.CONTROL && k.justPressed.S)
		{
			saveKeys();
			return;
		}
		if (k.pressed.CONTROL && (k.justPressed.Z || k.justPressed.Y))
		{
			if (k.justPressed.Y || k.pressed.SHIFT) redo();
			else undo();
			return;
		}
		if (k.justPressed.ESCAPE)
		{
			var now = haxe.Timer.stamp();
			if (hideUIInFull)
			{
				hideUIInFull = false;
				camUI.visible = true;
			}
			else if (selected != null)
				selected = null;
			else if (now - escStamp < 1.5)
				requestExit();
			else
			{
				escStamp = now;
				notify('Press ESC again to exit');
			}
			return;
		}
		if (k.justPressed.H)
		{
			hideUIInFull = !hideUIInFull;
			camUI.visible = !hideUIInFull;
		}
		if (k.justPressed.SPACE) togglePlayback();
		if (k.justPressed.TAB || k.justPressed.V) cycleViewMode();
		if (k.justPressed.N)
		{
			addAtPlayhead(0);
			addAtPlayhead(1);
			addAtPlayhead(2);
		}
		if (k.justPressed.ONE) addAtPlayhead(0);
		if (k.justPressed.TWO) addAtPlayhead(1);
		if (k.justPressed.THREE) addAtPlayhead(2);
		if (k.justPressed.FOUR) addAtPlayhead(3);
		if (k.justPressed.DELETE || k.justPressed.BACKSPACE) deleteSelected();
		if (k.justPressed.G) snapIndex = (snapIndex + 1) % SNAP_DIVS.length;
		if (k.justPressed.F)
		{
			freeCamX = liveX;
			freeCamY = liveY;
		}
		if (k.justPressed.R)
		{
			freeCamZoom = 0.5;
			freeCamX = liveX;
			freeCamY = liveY;
		}
		if (k.justPressed.B)
		{
			fixCorners = !fixCorners;
			notify('Corner fix: ' + (fixCorners ? 'ON' : 'OFF'));
		}
		if (k.justPressed.HOME) seekTo(0);
		if (k.justPressed.END) seekTo(songLen);
		if (k.justPressed.LEFT) stepPlayhead(-1);
		if (k.justPressed.RIGHT) stepPlayhead(1);
		if (k.justPressed.A) jumpKey(-1);
		if (k.justPressed.D) jumpKey(1);

		if (k.justPressed.C && selected != null)
		{
			clipboard = selected.clone();
			notify('Copied');
		}
		if (k.justPressed.P && clipboard != null)
		{
			pushUndo();
			var pasted = clipboard.clone();
			pasted.uid = nextUid++;
			if (pasted.track == 3) pasted.track = 0;
			pasted.time = snapMs(songPos);
			keyframes.push(pasted);
			sortKeyframes();
			selectKF(pasted);
			markDirty();
			notify('Pasted');
		}
	}

	function cycleViewMode()
	{
		viewMode = (viewMode + 1) % 3;
		if (viewMode == 0)
		{
			freeCamX = liveX;
			freeCamY = liveY;
			notify('View: FREE');
		}
		else if (viewMode == 1)
			notify('View: FOLLOW');
		else
			notify('View: GAME (H to hide UI)');
	}

	function stepPlayhead(dir:Int)
	{
		var steps = FlxG.keys.pressed.SHIFT ? 4 : 1;
		var div = SNAP_DIVS[snapIndex];
		var stepLen = div > 0 ? getBeatMsAt(songPos) / div : 40.0;
		seekTo(songPos + dir * stepLen * steps);
	}

	function jumpKey(dir:Int)
	{
		var target:CamKeyframe = null;
		if (dir > 0)
		{
			for (k in keyframes)
				if (k.time > songPos + 2) { target = k; break; }
		}
		else
		{
			var i = keyframes.length - 1;
			while (i >= 0 && target == null)
			{
				if (keyframes[i].time < songPos - 2) target = keyframes[i];
				i--;
			}
		}
		if (target == null) return;
		selectKF(target);
		seekTo(target.time);
	}

	inline function viewCenterX():Float
		return viewMode == 1 ? liveX : freeCamX;

	inline function viewCenterY():Float
		return viewMode == 1 ? liveY : freeCamY;

	inline function uiToWorldX(ux:Float):Float
		return viewCenterX() + (ux - VIEW_CX) / freeCamZoom;

	inline function uiToWorldY(uy:Float):Float
		return viewCenterY() + (uy - VIEW_CY) / freeCamZoom;

	function viewportInput(mx:Float, my:Float, elapsed:Float)
	{
		var overUI = (my < TOP_H) || (my >= TL_Y) || (mx >= INSP_X && my >= INSP_Y && my < INSP_Y + INSP_H);

		if (activeNumBox == null && curSongName != null)
		{
			var rotSpeed = (FlxG.keys.pressed.SHIFT ? 120.0 : 35.0) * elapsed;
			var dir = (FlxG.keys.pressed.E ? 1 : 0) - (FlxG.keys.pressed.Q ? 1 : 0);
			if (dir != 0)
			{
				if (FlxG.keys.justPressed.Q || FlxG.keys.justPressed.E) pushUndo();
				if (selected == null || selected.track != 2) addAtPlayhead(2);
				if (selected != null)
				{
					selected.angle += dir * rotSpeed;
					markDirty();
				}
			}
		}

		if (!overUI && FlxG.mouse.wheel != 0 && FlxG.keys.pressed.Z && curSongName != null)
		{
			pushUndo();
			if (selected == null || selected.track != 1) addAtPlayhead(1);
			if (selected != null)
			{
				var curZ = selected.zoom;
				if (Math.isNaN(curZ) || !Math.isFinite(curZ)) curZ = defaultCamZoom;
				selected.zoom = FlxMath.bound(curZ * Math.pow(1.06, FlxG.mouse.wheel), 0.05, 6.0);
				markDirty();
				notify('Zoom: ' + FlxMath.roundDecimal(selected.zoom, 3) + '  (R / number box to reset)');
			}
			return;
		}

		if (viewMode == 2) return;

		if (!overUI && FlxG.mouse.wheel != 0)
		{
			var wx = uiToWorldX(mx);
			var wy = uiToWorldY(my);
			freeCamZoom = FlxMath.bound(freeCamZoom * Math.pow(1.14, FlxG.mouse.wheel), 0.08, 3.0);
			if (viewMode == 0)
			{
				freeCamX = wx - (mx - VIEW_CX) / freeCamZoom;
				freeCamY = wy - (my - VIEW_CY) / freeCamZoom;
			}
		}

		if (viewMode == 0)
		{
			if (!overUI && (FlxG.mouse.justPressedRight || FlxG.mouse.justPressedMiddle)) isPanningScene = true;
			if (isPanningScene)
			{
				if (FlxG.mouse.pressedRight || FlxG.mouse.pressedMiddle)
				{
					freeCamX -= (mx - prevUiX) / freeCamZoom;
					freeCamY -= (my - prevUiY) / freeCamZoom;
				}
				else
					isPanningScene = false;
			}
		}

		if (!overUI && FlxG.mouse.justPressed && curSongName != null)
		{
			pushUndo();
			if (selected == null || !isPosTrack(selected.track)) addAtPlayhead(0);
			if (selected != null)
			{
				kfWorldPos(selected, selected.time);
				isDraggingGizmo = true;
				gizmoDragOffX = uiToWorldX(mx) - _tmpX;
				gizmoDragOffY = uiToWorldY(my) - _tmpY;
			}
		}

		if (isDraggingGizmo)
		{
			if (FlxG.mouse.pressed && selected != null && isPosTrack(selected.track))
			{
				var tx = uiToWorldX(mx) - gizmoDragOffX;
				var ty = uiToWorldY(my) - gizmoDragOffY;
				if (FlxG.keys.pressed.CONTROL)
				{
					tx = Math.round(tx / 10.0) * 10.0;
					ty = Math.round(ty / 10.0) * 10.0;
				}

				var isVirt = (selected.track == 3 && !keyframes.contains(selected));
				if (selected.targetMode >= 0)
				{
					var a = actorAt(selected.targetMode);
					if (a != null)
					{
						tx -= a.anchorX;
						ty -= a.anchorY;
					}
				}
				else if (!isVirt)
					selected.targetMode = TM_XY;

				var nx = FlxMath.roundDecimal(tx, 1);
				var ny = FlxMath.roundDecimal(ty, 1);
				if (!(isVirt && nx == selected.x && ny == selected.y))
				{
					if (isVirt) keepSec(selected);
					selected.x = nx;
					selected.y = ny;
					markDirty();
				}
			}
			else
				isDraggingGizmo = false;
		}
	}

	inline function setCamZoom(z:Float)
	{
		if (camGame.zoom != z) camGame.zoom = z;
	}

	function fitCamToAngle(deg:Float)
	{
		var w:Int = FlxG.width;
		var h:Int = FlxG.height;
		if (fixCorners && Math.abs(deg % 360.0) > 0.01)
		{
			var diag:Int = Math.ceil(Math.sqrt(w * w + h * h)) + 2;
			w = diag;
			h = diag;
		}

		if (w != camGame.width || h != camGame.height)
		{
			camGame.width = w;
			camGame.height = h;
			camGame.x = (FlxG.width - w) * 0.5;
			camGame.y = (FlxG.height - h) * 0.5;
		}
	}

	function applyView()
	{
		if (Math.isNaN(freeCamZoom) || !Math.isFinite(freeCamZoom)) freeCamZoom = 0.5;
		if (Math.isNaN(freeCamX) || !Math.isFinite(freeCamX)) freeCamX = liveX;
		if (Math.isNaN(freeCamY) || !Math.isFinite(freeCamY)) freeCamY = liveY;
		freeCamZoom = FlxMath.bound(freeCamZoom, 0.08, 3.0);

		var z = liveZoom + (enableBeatBop ? bopZoomOffset : 0);

		if (viewMode == 0 || viewMode == 1)
		{
			fitCamToAngle(0);

			var cx = viewMode == 1 ? liveX : freeCamX;
			var cy = viewMode == 1 ? liveY : freeCamY;

			var offX = (VIEW_CX - FlxG.width * 0.5) / freeCamZoom;
			var offY = (VIEW_CY - FlxG.height * 0.5) / freeCamZoom;

			if (camGame.angle != 0) camGame.angle = 0;
			setCamZoom(freeCamZoom);
			camGame.scroll.set(cx - FlxG.width * 0.5 - offX, cy - FlxG.height * 0.5 - offY);

			for (a in actors)
				if (a.marker != null) a.marker.visible = (a.char != null && a.char.visible);

			positionGizmo(gizmoLive, liveX, liveY, z, liveAngle);
			if (selected != null)
			{
				var kx = liveX;
				var ky = liveY;
				if (isPosTrack(selected.track))
				{
					kfWorldPos(selected, selected.time);
					kx = _tmpX;
					ky = _tmpY;
				}
				var kz = (selected.track == 1) ? selected.zoom : liveZoom;
				var ka = (selected.track == 2) ? selected.angle : liveAngle;
				positionGizmo(gizmoTarget, kx, ky, kz, ka);
			}
			else
				gizmoTarget.visible = false;
		}
		else
		{
			fitCamToAngle(liveAngle);

			if (camGame.angle != liveAngle) camGame.angle = liveAngle;
			setCamZoom(z);
			camGame.scroll.set(liveX - camGame.width * 0.5, liveY - camGame.height * 0.5);

			gizmoLive.visible = false;
			gizmoTarget.visible = false;
			for (a in actors)
				if (a.marker != null) a.marker.visible = false;
		}
	}

	function positionGizmo(spr:FlxSprite, cx:Float, cy:Float, z:Float, ang:Float)
	{
		spr.visible = true;
		spr.setPosition(cx - 320, cy - 180);
		var s = 2.0 / Math.max(0.05, z);
		spr.scale.set(s, s);
		spr.angle = -ang;
	}

	inline function msToTimelineX(ms:Float):Float
		return TRACK_LEFT + (ms - tlScrollMs) * tlZoomPxPerMs;

	inline function timelineXToMs(px:Float):Float
		return tlScrollMs + (px - TRACK_LEFT) / tlZoomPxPerMs;

	function clampTl()
	{
		var span = TL_W - TRACK_LEFT;
		tlZoomPxPerMs = FlxMath.bound(tlZoomPxPerMs, Math.max(0.015, span / (songLen + 900)), 2.5);
		tlScrollMs = FlxMath.bound(tlScrollMs, -500, Math.max(-500, songLen + 400 - span / tlZoomPxPerMs));
	}

	function timelineInput(lx:Float, my:Float)
	{
		var ly = my - TL_Y;
		var inside = lx >= 0 && lx < TL_W && ly >= 0 && ly < TL_H;
		updateSecVirt();

		if (inside && FlxG.mouse.wheel != 0)
		{
			tlUserScrolledCooldown = 2.5;
			if (FlxG.keys.pressed.CONTROL || FlxG.keys.pressed.SHIFT)
			{
				var focusMs = timelineXToMs(lx);
				tlZoomPxPerMs *= Math.pow(1.18, FlxG.mouse.wheel);
				clampTl();
				tlScrollMs = focusMs - (lx - TRACK_LEFT) / tlZoomPxPerMs;
			}
			else
				tlScrollMs -= FlxG.mouse.wheel * ((TL_W - TRACK_LEFT) / tlZoomPxPerMs) * 0.12;
			clampTl();
		}

		var trackIdx = -1;
		for (tr in 0...4)
			if (ly >= TRACK_Y[tr] && ly < TRACK_Y[tr] + trH(tr)) trackIdx = tr;

		if (inside && lx < TRACK_LEFT && FlxG.mouse.justPressed && trackIdx >= 0)
			addAtPlayhead(trackIdx);

		if (inside && lx >= TRACK_LEFT && FlxG.mouse.justPressed)
		{
			var now = haxe.Timer.stamp();
			var isDouble = now - lastTlClickStamp < 0.42 && Math.abs(lx - lastTlClickX) < 8;
			lastTlClickStamp = now;
			lastTlClickX = lx;

			var hitKF:CamKeyframe = null;
			var hitRightEdge = false;
			if (trackIdx >= 0)
			{
				var cand = trackIdx == 3 ? secVirt.concat(keyframes) : keyframes;
				var i = cand.length - 1;
				while (i >= 0)
				{
					var k = cand[i];
					if (k.track == trackIdx)
					{
						var x0 = msToTimelineX(k.time);
						var x1 = Math.max(msToTimelineX(k.time + k.dur), x0 + 10);
						if (lx >= x0 - 4 && lx <= x1 + 4)
						{
							hitKF = k;
							hitRightEdge = lx >= x1 - 7 && x1 - x0 > 14;
							break;
						}
					}
					i--;
				}
			}

			if (hitKF != null)
			{
				selectKF(hitKF);
				pushUndo();
				if (hitRightEdge) resizingKF = hitKF;
				else
				{
					draggingKF = hitKF;
					kfDragOffsetMs = timelineXToMs(lx) - hitKF.time;
				}
			}
			else if (trackIdx >= 0 && trackIdx < 3 && isDouble && curSongName != null)
				addKeyAt(snapMs(timelineXToMs(lx)), trackIdx);
			else if (trackIdx == 3 && isDouble && curSongName != null)
				addSecKeyAtTime(timelineXToMs(lx));
			else
				startTimelineScrub(lx);
		}

		if (isScrubbing)
		{
			if (FlxG.mouse.pressed) seekTo(timelineXToMs(lx));
			else
			{
				isScrubbing = false;
				if (wasPlayingBeforeScrub)
				{
					wasPlayingBeforeScrub = false;
					startPlayback();
				}
			}
		}

		if (draggingKF != null)
		{
			if (FlxG.mouse.pressed)
			{
				var newT = FlxMath.bound(snapMs(timelineXToMs(lx) - kfDragOffsetMs), 0, songLen);
				if (draggingKF.track == 3)
				{
					var oldT = draggingKF.time;
					if (Math.abs(newT - oldT) >= 1.0)
					{
						keepSec(draggingKF);
						draggingKF.time = newT;
						secKeyMoved(draggingKF, oldT);
						sortKeyframes();
						markDirty();
					}
				}
				else
				{
					draggingKF.time = newT;
					sortKeyframes();
					markDirty();
				}
			}
			else
				draggingKF = null;
		}

		if (resizingKF != null)
		{
			if (FlxG.mouse.pressed)
			{
				keepSec(resizingKF);
				resizingKF.dur = Math.max(0, Math.min(songLen, snapMs(timelineXToMs(lx))) - resizingKF.time);
				markDirty();
			}
			else
				resizingKF = null;
		}
	}

	function startTimelineScrub(lx:Float)
	{
		isScrubbing = true;
		if (isPlaying)
		{
			wasPlayingBeforeScrub = true;
			pausePlayback();
		}
		seekTo(timelineXToMs(lx));
	}

	function tlNeedsRedraw():Bool
	{
		var u = selected != null ? selected.uid : 0;
		if (tlSig[0] == tlScrollMs && tlSig[1] == tlZoomPxPerMs && tlSig[2] == kfVer && tlSig[3] == u) return false;
		tlSig[0] = tlScrollMs;
		tlSig[1] = tlZoomPxPerMs;
		tlSig[2] = kfVer;
		tlSig[3] = u;
		return true;
	}

	function fillTimelineRect(x:Float, y:Float, w:Float, h:Float, col:Int)
	{
		var x0 = Math.max(TRACK_LEFT, x);
		var x1 = Math.min(TL_W, x + w);
		if (x1 <= x0 || h <= 0) return;
		fill(tlCanvas.pixels, Math.floor(x0), y, Math.ceil(x1 - x0), h, col);
	}

	function updatePlayhead()
	{
		var px = msToTimelineX(songPos) - 1;
		var show = px >= TRACK_LEFT && px < TL_W - 2;
		playheadSpr.visible = show;
		if (show) playheadSpr.x = Math.floor(px);
	}

	function drawTimeline()
	{
		updateSecVirt();
		var bm = tlCanvas.pixels;
		fill(bm, 0, 0, TL_W, TL_H, 0xFF1A1A1A);

		var endMs = tlScrollMs + (TL_W - TRACK_LEFT) / tlZoomPxPerMs;

		for (tr in 0...4)
			fillTimelineRect(TRACK_LEFT, TRACK_Y[tr], TL_W - TRACK_LEFT, trH(tr), tr == 3 ? 0xFF282828 : (tr % 2 == 0 ? 0xFF222222 : 0xFF1D1D1D));

		for (i in 0...secTimes.length)
		{
			var s0 = secTimes[i];
			var s1 = i + 1 < secTimes.length ? secTimes[i + 1] : songLen;
			if (s1 < tlScrollMs || s0 > endMs) continue;
			var a = actorAt(secTargetWho[i]);
			var sCol = a != null ? a.secColor : 0xFF444444;
			var x0 = msToTimelineX(s0);
			fillTimelineRect(x0, SEC_Y, msToTimelineX(s1) - x0 - 1, SEC_H, sCol);
		}

		for (rt in rulerTexts) rt.visible = false;
		var rIdx = 0;
		var avgBeatMs = 60000.0 / Math.max(1, Conductor.bpm);
		var labelEveryBeats = 4;
		while (labelEveryBeats * avgBeatMs * tlZoomPxPerMs < 72 && labelEveryBeats < 256)
			labelEveryBeats *= 2;
		var drawSubBeats = avgBeatMs * tlZoomPxPerMs >= 8;

		for (i in findBeatIdx(Math.max(0, tlScrollMs))...beatTimes.length)
		{
			var bt = beatTimes[i];
			if (bt > endMs) break;
			var isMeasure = i % 4 == 0;
			if (!isMeasure && !drawSubBeats) continue;

			var bx = msToTimelineX(bt);
			fillTimelineRect(bx, isMeasure ? 8 : 14, 1, isMeasure ? 14 : 8, 0xFF777777);
			fillTimelineRect(bx, TRACK_Y[3], 1, TRACK_Y[2] + TRACK_H - TRACK_Y[3], isMeasure ? 0xFF333333 : 0xFF272727);

			if (i % labelEveryBeats == 0 && rIdx < rulerTexts.length)
			{
				var rt = rulerTexts[rIdx++];
				rt.visible = true;
				rt.setPosition(bx + 3, TL_Y + 2);
				rt.text = '${FlxStringUtil.formatTime(Math.max(0, bt) / 1000, true)} (b$i)';
			}
		}

		var rowCount = Std.int(Math.max(1, actors.length));
		var gap = rowCount <= 4 ? 1 : 0;
		var rowH = Std.int(Math.max(2, Math.floor((26 - gap * (rowCount - 1)) / rowCount)));
		for (i in 0...rowCount)
			fillTimelineRect(TRACK_LEFT, NOTE_ROW_Y + i * (rowH + gap), TL_W - TRACK_LEFT, rowH, 0xFF1D1D1D);

		var lastPx = [for (_ in 0...rowCount) -99];
		var ni = findNoteIdx(tlScrollMs - 100);
		while (ni < chartNotes.length)
		{
			var n = chartNotes[ni++];
			if (n.t > endMs) break;
			if (n.who < 0 || n.who >= rowCount) continue;
			var nx = msToTimelineX(n.t);
			var nw = Math.max(2, n.len * tlZoomPxPerMs);
			if (nw < 4 && Std.int(nx) == lastPx[n.who]) continue;
			lastPx[n.who] = Std.int(nx);
			fillTimelineRect(nx, NOTE_ROW_Y + n.who * (rowH + gap), nw, rowH, actors[n.who].color);
		}

		for (bt in blockTexts) bt.visible = false;
		var bIdx = 0;
		function drawKf(k:CamKeyframe, virt:Bool)
		{
			var tr = k.track;
			var th = trH(tr);
			var x0 = msToTimelineX(k.time);
			var x1 = Math.max(msToTimelineX(k.time + k.dur), x0 + 8);
			if (x1 < TRACK_LEFT || x0 > TL_W) return;

			var isSel = k == selected;
			var bodyCol = isSel ? TRACK_SEL[tr] : TRACK_DARK[tr];
			var edgeCol = isSel ? FlxColor.YELLOW : TRACK_COLORS[tr];
			if (virt)
			{
				bodyCol = isSel ? 0xFF6E6E6E : 0xFF424242;
				if (!isSel) edgeCol = 0xFFCCCCCC;
			}
			fillTimelineRect(x0, TRACK_Y[tr] + 5, x1 - x0, th - 10, bodyCol);
			fillTimelineRect(x0 - 2, TRACK_Y[tr] + 2, 5, th - 4, edgeCol);
			if (x1 - x0 > 14) fillTimelineRect(x1 - 3, TRACK_Y[tr] + 5, 3, th - 10, 0xFFDDDDDD);

			if (x1 - x0 > 48 && bIdx < blockTexts.length && x0 >= TRACK_LEFT - 10)
			{
				var bt = blockTexts[bIdx++];
				bt.visible = true;
				bt.setPosition(Math.max(TRACK_LEFT + 4, x0 + 6), TL_Y + TRACK_Y[tr] + Std.int((th - 12) / 2));
				bt.text = if (isPosTrack(tr))
					targetTag(k.targetMode) + (virt ? ' (def)' : ' (${k.ease})');
				else if (tr == 1)
					'z:${FlxMath.roundDecimal(k.zoom, 2)} (${k.ease})';
				else
					'${FlxMath.roundDecimal(k.angle, 1)} (${k.ease})';
			}
		}

		for (v in secVirt) drawKf(v, true);
		for (k in keyframes) drawKf(k, false);

		fill(bm, 0, 0, TRACK_LEFT, TL_H, 0xFF141414);
		tlCanvas.dirty = true;
	}

	function btnsInput(mx:Float, my:Float):Bool
	{
		var clickedAny = false;
		for (b in btns)
		{
			var hover = mx >= b.x && mx < b.x + b.w && my >= b.y && my < b.y + b.h;
			b.bg.color = hover ? BTN_HOVER : (b.active ? BTN_ACTIVE : BTN_BASE);
			if (hover && FlxG.mouse.justPressed && !clickedAny)
			{
				clickedAny = true;
				if (activeNumBox != null) endBoxEdit(true);
				b.onClick();
				if (modalGroup.visible) return true;
			}
		}
		return clickedAny;
	}

	function boxesInput(mx:Float, my:Float):Bool
	{
		var interacted = false;
		for (nb in numBoxes)
		{
			var hover = mx >= nb.x && mx < nb.x + nb.w && my >= nb.y && my < nb.y + nb.h;
			if (hover && FlxG.mouse.justPressed)
			{
				interacted = true;
				if (activeNumBox != nb)
				{
					if (activeNumBox != null) endBoxEdit(true);
					if (curSongName != null)
					{
						activeNumBox = nb;
						nb.editing = true;
						nb.buf = Std.string(FlxMath.roundDecimal(nb.getter(), nb.decimals));
						nb.cur = nb.buf.length;
						ClientPrefs.toggleVolumeKeys(false);
					}
				}
				else
				{
					var cw = nb.valTxt.textField.textWidth / Math.max(1, nb.buf.length + 1);
					if (!(cw > 1)) cw = 7.2;
					nb.cur = Std.int(FlxMath.bound(Math.round((mx - nb.valTxt.x) / cw), 0, nb.buf.length));
				}
			}
			else if (!hover && FlxG.mouse.justPressed && activeNumBox == nb)
				endBoxEdit(true);

			if (hover && FlxG.mouse.wheel != 0 && !nb.editing && curSongName != null)
			{
				interacted = true;
				var mult = FlxG.keys.pressed.SHIFT ? 5.0 : (FlxG.keys.pressed.CONTROL ? 0.1 : 1.0);
				nb.setter(nb.getter() + FlxG.mouse.wheel * nb.step * mult);
			}

			nb.bg.color = nb.editing ? 0xFF5A4A1C : (hover ? 0xFF2A2A2A : 0xFF141414);
		}
		return interacted;
	}

	static function keyToChar(k:Int):String
	{
		if (k >= 48 && k <= 57) return String.fromCharCode(k);
		if (k >= 96 && k <= 105) return String.fromCharCode(k - 48);
		if (k == FlxKey.PERIOD || k == FlxKey.NUMPADPERIOD || k == FlxKey.COMMA) return '.';
		if (k == FlxKey.MINUS || k == FlxKey.NUMPADMINUS) return '-';
		return '';
	}

	function typeInBox()
	{
		var nb = activeNumBox;
		if (nb == null)
		{
			nbRepKey = -1;
			return;
		}

		var key:Int = FlxG.keys.firstJustPressed();
		if (key >= 0)
		{
			nbRepKey = key;
			nbRepT = -0.38;
		}
		else if (nbRepKey >= 0)
		{
			var repeatable = nbRepKey == FlxKey.LEFT || nbRepKey == FlxKey.RIGHT || nbRepKey == FlxKey.UP || nbRepKey == FlxKey.DOWN
				|| nbRepKey == FlxKey.BACKSPACE || nbRepKey == FlxKey.DELETE;
			var rk:FlxKey = nbRepKey;
			if (repeatable && FlxG.keys.checkStatus(rk, PRESSED))
			{
				nbRepT += FlxG.elapsed;
				if (nbRepT >= 0.05)
				{
					nbRepT -= 0.05;
					key = nbRepKey;
				}
			}
			else
				nbRepKey = -1;
		}
		if (key < 0) return;

		nb.cur = Std.int(FlxMath.bound(nb.cur, 0, nb.buf.length));

		var c = keyToChar(key);
		if (c == '-')
		{
			if (nb.buf.startsWith('-'))
			{
				nb.buf = nb.buf.substr(1);
				nb.cur = Std.int(Math.max(0, nb.cur - 1));
			}
			else
			{
				nb.buf = '-' + nb.buf;
				nb.cur++;
			}
		}
		else if (c == '.')
		{
			if (nb.buf.indexOf('.') < 0)
			{
				nb.buf = nb.buf.substr(0, nb.cur) + '.' + nb.buf.substr(nb.cur);
				nb.cur++;
			}
		}
		else if (c != '')
		{
			nb.buf = nb.buf.substr(0, nb.cur) + c + nb.buf.substr(nb.cur);
			nb.cur++;
		}
		else if (key == FlxKey.BACKSPACE)
		{
			if (nb.cur > 0)
			{
				nb.buf = nb.buf.substr(0, nb.cur - 1) + nb.buf.substr(nb.cur);
				nb.cur--;
			}
		}
		else if (key == FlxKey.DELETE)
		{
			if (nb.cur < nb.buf.length) nb.buf = nb.buf.substr(0, nb.cur) + nb.buf.substr(nb.cur + 1);
		}
		else if (key == FlxKey.LEFT)
			nb.cur = Std.int(Math.max(0, nb.cur - 1));
		else if (key == FlxKey.RIGHT)
			nb.cur = Std.int(Math.min(nb.buf.length, nb.cur + 1));
		else if (key == FlxKey.HOME)
			nb.cur = 0;
		else if (key == FlxKey.END)
			nb.cur = nb.buf.length;
		else if (key == FlxKey.UP || key == FlxKey.DOWN)
		{
			var v = Std.parseFloat(nb.buf);
			if (Math.isNaN(v)) v = nb.getter();
			var mult = FlxG.keys.pressed.SHIFT ? 5.0 : (FlxG.keys.pressed.CONTROL ? 0.1 : 1.0);
			v = FlxMath.roundDecimal(v + (key == FlxKey.UP ? 1 : -1) * nb.step * mult, nb.decimals);
			nb.setter(v);
			nb.buf = Std.string(FlxMath.roundDecimal(nb.getter(), nb.decimals));
			nb.cur = nb.buf.length;
		}
		else if (key == FlxKey.ENTER) endBoxEdit(true);
		else if (key == FlxKey.ESCAPE) endBoxEdit(false);
	}

	function endBoxEdit(apply:Bool)
	{
		if (activeNumBox == null) return;
		if (apply)
		{
			var v = Std.parseFloat(activeNumBox.buf);
			if (!Math.isNaN(v)) activeNumBox.setter(v);
		}
		activeNumBox.editing = false;
		activeNumBox = null;
		ClientPrefs.toggleVolumeKeys(true);
	}

	inline function setTxt(tf:FlxText, s:String)
	{
		if (tf.text != s) tf.text = s;
	}

	function syncUI()
	{
		setTxt(btnPlay.label, isPlaying ? 'Pause' : 'Play');
		btnPlay.active = isPlaying;
		setTxt(btnEase.label, 'Ease: ' + (selected != null ? selected.ease : '-') + ' v');

		setTxt(btnViewMode.label, viewMode == 0 ? 'View: FREE' : (viewMode == 1 ? 'View: FOLLOW' : 'View: GAME'));
		btnViewMode.active = viewMode != 0;

		setTxt(btnBop.label, enableBeatBop ? 'Bop: ON' : 'Bop: OFF');
		btnBop.active = enableBeatBop;

		var div = SNAP_DIVS[snapIndex];
		setTxt(btnSnap.label, div == 0 ? 'Snap: OFF' : (div == 1 ? 'Snap: Beat' : 'Snap: 1/$div'));

		btnAddPos.active = selected != null && selected.track == 0;
		btnAddZoom.active = selected != null && selected.track == 1;
		btnAddAngle.active = selected != null && selected.track == 2;
		btnAddSec.active = selected != null && selected.track == 3;
		btnSave.active = unsavedChanges;
		setTxt(btnSave.label, unsavedChanges ? 'Save *' : 'Save');

		var isPos = selected != null && isPosTrack(selected.track);
		btnTargetAuto.active = isPos && selected.targetMode == TM_AUTO;
		btnTargetXY.active = isPos && selected.targetMode == TM_XY;
		btnTargetActor.active = isPos && selected.targetMode >= 0;

		var shownIdx = (isPos && selected.targetMode >= 0) ? selected.targetMode : pickerActorIdx;
		var shownActor = actorAt(shownIdx);
		var actorLbl = shownActor != null ? shownActor.label : '-';
		if (actorLbl.length > 18) actorLbl = actorLbl.substr(0, 17) + '.';
		setTxt(btnTargetActor.label, actorLbl);

		for (eb in easeBtns)
			eb.active = selected != null && selected.ease == eb.tag;

		for (nb in numBoxes)
		{
			if (nb.editing) setTxt(nb.valTxt, nb.buf.substr(0, nb.cur) + '|' + nb.buf.substr(nb.cur));
			else setTxt(nb.valTxt, Std.string(FlxMath.roundDecimal(nb.getter(), nb.decimals)));
		}

		var clock = FlxStringUtil.formatTime(Math.max(0, songPos) / 1000, true);
		setTxt(topTimeTxt, '$clock | Beat ${FlxMath.roundDecimal(getBeatFloatAt(songPos), 2)} | (${Math.round(liveX)}, ${Math.round(liveY)}) Z:${FlxMath.roundDecimal(liveZoom, 2)}');
	}

	function findBeatIdx(ms:Float):Int
	{
		var lo = 0;
		var hi = beatTimes.length - 1;
		if (hi <= 0) return 0;
		while (lo < hi)
		{
			var mid = (lo + hi + 1) >> 1;
			if (beatTimes[mid] <= ms) lo = mid;
			else hi = mid - 1;
		}
		return lo;
	}

	function findNoteIdx(ms:Float):Int
	{
		var lo = 0;
		var hi = chartNotes.length;
		while (lo < hi)
		{
			var mid = (lo + hi) >> 1;
			if (chartNotes[mid].t < ms) lo = mid + 1;
			else hi = mid;
		}
		return lo;
	}

	function getBeatMsAt(ms:Float):Float
	{
		if (beatTimes.length < 2) return 60000.0 / Math.max(1, Conductor.bpm);
		var i = findBeatIdx(ms);
		var d = i + 1 < beatTimes.length ? beatTimes[i + 1] - beatTimes[i] : beatTimes[i] - beatTimes[i - 1];
		return d > 1 ? d : 500.0;
	}

	function getBeatFloatAt(ms:Float):Float
	{
		if (beatTimes.length == 0) return 0;
		var i = findBeatIdx(ms);
		return i + (ms - beatTimes[i]) / getBeatMsAt(ms);
	}

	function snapMs(ms:Float):Float
	{
		var div = SNAP_DIVS[snapIndex];
		if (div <= 0 || beatTimes.length == 0) return Math.max(0, Math.round(ms));
		var b0 = beatTimes[findBeatIdx(ms)];
		var sub = getBeatMsAt(ms) / div;
		return Math.max(0, b0 + Math.round((ms - b0) / sub) * sub);
	}

	function saveKey():String
		return 'camEditorV2_' + Paths.formatToSongPath(curSongName);

	function saveKeys()
	{
		if (curSongName == null) return;
		var rawList = [for (k in keyframes) {
			tr: k.track, t: k.time, d: k.dur, e: k.ease,
			tm: k.targetMode, x: k.x, y: k.y, z: k.zoom, a: k.angle
		}];
		Reflect.setField(FlxG.save.data, saveKey(), Json.stringify({v: 4, list: rawList, hid: secHidden}));
		FlxG.save.flush();
		unsavedChanges = false;
		notify('Saved (${keyframes.length} keys)');
	}

	function mapLegacyTarget(oldTm:Int):Int
	{
		return switch (oldTm)
		{
			case 0: TM_AUTO;
			case 1: playerActorIdx;
			case 2: oppActorIdx;
			case 3: gfActorIdx >= 0 ? gfActorIdx : oppActorIdx;
			default: TM_XY;
		}
	}

	function loadKeys()
	{
		keyframes = [];
		secHidden = [];
		selected = null;
		nextUid = 1;
		kfVer++;
		unsavedChanges = false;
		var raw:Dynamic = Reflect.field(FlxG.save.data, saveKey());
		if (raw == null) return;
		try
		{
			var parsed:Dynamic = Json.parse(Std.string(raw));
			var ver = parsed.v != null ? Std.int(parsed.v) : 2;
			var arr:Array<Dynamic> = parsed.list;
			if (arr == null) return;
			if (parsed.hid != null)
				secHidden = [for (v in (parsed.hid : Array<Dynamic>)) Std.parseFloat(Std.string(v))];

			for (o in arr)
			{
				var tm = o.tm != null ? Std.int(o.tm) : (ver >= 4 ? TM_XY : 4);
				if (ver < 4) tm = mapLegacyTarget(tm);
				if (tm >= actors.length) tm = TM_XY;

				if (ver >= 3)
				{
					var k = new CamKeyframe(o.tr != null ? Std.int(o.tr) : 0);
					k.uid = nextUid++;
					k.time = o.t != null ? o.t : 0;
					k.dur = o.d != null ? o.d : 500;
					k.ease = o.e != null ? Std.string(o.e) : 'quadOut';
					k.targetMode = tm;
					k.x = o.x != null ? o.x : 640;
					k.y = o.y != null ? o.y : 360;
					k.zoom = o.z != null ? o.z : defaultCamZoom;
					k.angle = o.a != null ? o.a : 0;
					keyframes.push(k);
				}
				else
				{
					var flags = [o.up != false, o.uz == true, o.ua == true];
					for (tr in 0...3)
					{
						if (!flags[tr]) continue;
						var k = new CamKeyframe(tr);
						k.uid = nextUid++;
						k.time = o.t != null ? o.t : 0;
						k.dur = o.d != null ? o.d : 500;
						k.ease = o.e != null ? Std.string(o.e) : 'quadOut';
						k.targetMode = tm;
						k.x = o.x != null ? o.x : 640;
						k.y = o.y != null ? o.y : 360;
						k.zoom = o.z != null ? o.z : defaultCamZoom;
						k.angle = o.a != null ? o.a : 0;
						keyframes.push(k);
					}
				}
			}
			sortKeyframes();
		}
		catch (_:Dynamic)
		{
			keyframes = [];
			secHidden = [];
		}
	}

	function buildLua():String
	{
		var out = [
			'-- by zokx (from CameraEditor)',
			'local FIX_CORNERS = ' + (fixCorners ? 'true' : 'false'),
			'',
			'local EVENTS = {'
		];

		if (effVer != kfVer) buildEffPos();
		var exportList:Array<CamKeyframe> = [for (k in keyframes) if (k.track == 1 || k.track == 2) k];
		for (k in effPos) exportList.push(k);
		exportList.sort((a, b) -> {
			if (a.time < b.time) return -1;
			if (a.time > b.time) return 1;
			var ta = a.track == 3 ? 0 : a.track;
			var tb = b.track == 3 ? 0 : b.track;
			if (ta != tb) return ta - tb;
			return a.uid - b.uid;
		});

		for (k in exportList)
		{
			var instant = k.dur <= 0 || k.ease == 'INSTANT';
			var f = [
				'tr = ' + (k.track == 3 ? 0 : k.track),
				't = ' + Math.round(k.time),
				'd = ' + (instant ? 0 : FlxMath.roundDecimal(k.dur / 1000, 3)),
				'e = "' + (instant ? 'linear' : k.ease) + '"'
			];
			if (isPosTrack(k.track))
			{
				if (k.targetMode == TM_AUTO) f.push('auto = true');
				else if (k.targetMode >= 0)
				{
					var a = actorAt(k.targetMode);
					if (a != null && a.luaWho != null)
					{
						f.push('who = "${a.luaWho}"');
						f.push('x = ' + FlxMath.roundDecimal(k.x, 2));
						f.push('y = ' + FlxMath.roundDecimal(k.y, 2));
					}
					else
					{
						var wx = (a != null ? a.anchorX : 0) + k.x;
						var wy = (a != null ? a.anchorY : 0) + k.y;
						f.push('x = ' + FlxMath.roundDecimal(wx, 2));
						f.push('y = ' + FlxMath.roundDecimal(wy, 2));
					}
				}
				else
				{
					f.push('x = ' + FlxMath.roundDecimal(k.x, 2));
					f.push('y = ' + FlxMath.roundDecimal(k.y, 2));
				}
			}
			else if (k.track == 1)
				f.push('zoom = ' + FlxMath.roundDecimal(k.zoom, 4));
			else
				f.push('angle = ' + FlxMath.roundDecimal(k.angle, 3));

			out.push('    {' + f.join(', ') + '},');
		}
		out.push('}');
		out.push(LUA_RUNTIME);
		return out.join('\n');
	}

	static var LUA_RUNTIME:String = '
local idx = 0
local lastT = -999999
local forced = false

local function camHalfW()
    return (getProperty("camGame.width") or screenWidth) * 0.5
end

local function camHalfH()
    return (getProperty("camGame.height") or screenHeight) * 0.5
end

local baseW, baseH = screenWidth, screenHeight
local rotDiag = math.ceil(math.sqrt(baseW * baseW + baseH * baseH)) + 2
local lastRotW, lastRotH = baseW, baseH

local function fitRotation()
    if not FIX_CORNERS then return end
    local a = getProperty("camGame.angle") or 0
    local w, h = baseW, baseH
    if math.abs(a % 360) > 0.01 then
        w, h = rotDiag, rotDiag
    end
    if w ~= lastRotW or h ~= lastRotH then
        lastRotW, lastRotH = w, h
        setProperty("camGame.width", w)
        setProperty("camGame.height", h)
        setProperty("camGame.x", (baseW - w) * 0.5)
        setProperty("camGame.y", (baseH - h) * 0.5)
    end
end

local function releaseCam()
    forced = false
    cancelTween("camEdX")
    cancelTween("camEdY")
    setProperty("isCameraOnForcedPos", false)
    if gfSection then cameraSetTarget("gf")
    elseif mustHitSection then cameraSetTarget("boyfriend")
    else cameraSetTarget("dad") end
end

local function fire(ev)
    if ev.tr == 0 then
        cancelTween("camEdX")
        cancelTween("camEdY")
        if ev.auto then
            releaseCam()
        elseif ev.x then
            local x, y = ev.x, ev.y
            if ev.who then
                local px, py = getProperty("camFollow.x"), getProperty("camFollow.y")
                cameraSetTarget(ev.who)
                x = x + getProperty("camFollow.x")
                y = y + getProperty("camFollow.y")
                setProperty("camFollow.x", px)
                setProperty("camFollow.y", py)
            end
            forced = true
            setProperty("isCameraOnForcedPos", true)
            if ev.d <= 0 then
                setProperty("camFollow.x", x)
                setProperty("camFollow.y", y)
                setProperty("camGame.scroll.x", x - camHalfW())
                setProperty("camGame.scroll.y", y - camHalfH())
            else
                setProperty("camFollow.x", getProperty("camGame.scroll.x") + camHalfW())
                setProperty("camFollow.y", getProperty("camGame.scroll.y") + camHalfH())
                doTweenX("camEdX", "camFollow", x, ev.d, ev.e)
                doTweenY("camEdY", "camFollow", y, ev.d, ev.e)
            end
        end
    elseif ev.tr == 1 and ev.zoom then
        cancelTween("camEdZoom")
        setProperty("defaultCamZoom", ev.zoom)
        if ev.d <= 0 then
            setProperty("camGame.zoom", ev.zoom)
        else
            doTweenZoom("camEdZoom", "camGame", ev.zoom, ev.d, ev.e)
        end
    elseif ev.tr == 2 and ev.angle then
        cancelTween("camEdAngle")
        if ev.d <= 0 then
            setProperty("camGame.angle", ev.angle)
        else
            doTweenAngle("camEdAngle", "camGame", ev.angle, ev.d, ev.e)
        end
    end
end

function onUpdatePost(elapsed)
    local T = getSongPosition()
    if T < 0 then return end
    if T < lastT - 250 then idx = 0; releaseCam() end
    lastT = T
    while idx < #EVENTS and EVENTS[idx + 1].t <= T do
        idx = idx + 1
        fire(EVENTS[idx])
    end
    fitRotation()
    if forced then
        setProperty("camGame.scroll.x", getProperty("camFollow.x") - camHalfW())
        setProperty("camGame.scroll.y", getProperty("camFollow.y") - camHalfH())
    end
end
';

	function cleanupFileRef()
	{
		if (fileRef != null)
		{
			fileRef.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onExportDone);
			fileRef.removeEventListener(Event.CANCEL, onExportCancel);
			fileRef.removeEventListener(IOErrorEvent.IO_ERROR, onExportErr);
			fileRef = null;
		}
	}

	function onExportDone(_:Event)
	{
		cleanupFileRef();
		notify('Saved camera.lua (put in data/${Paths.formatToSongPath(curSongName)}/)');
	}

	function onExportCancel(_:Event)
	{
		cleanupFileRef();
	}

	function onExportErr(_:IOErrorEvent)
	{
		cleanupFileRef();
		notify('Failed to save file');
	}

	function exportLua()
	{
		if (curSongName == null) return;
		cleanupFileRef();
		fileRef = new FileReference();
		fileRef.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onExportDone);
		fileRef.addEventListener(Event.CANCEL, onExportCancel);
		fileRef.addEventListener(IOErrorEvent.IO_ERROR, onExportErr);
		fileRef.save(buildLua(), 'camera.lua');
	}

	function copyLua()
	{
		if (curSongName == null) return;
		Clipboard.text = buildLua();
		notify('Copied Lua to clipboard');
	}

	function showHelp()
	{
		helpPage = (helpPage + 1) % 2;
		if (helpPage == 1)
			notify('TAB: view | 1-4: keys | LMB: drag cam | Space: play');
		else
			notify('Z+Wheel: zoom | Q/E: rotate | R: reset | B: corners | Ctrl+S: save | H: UI');
	}

	function requestExit()
	{
		guardUnsaved(exitToMenu);
	}

	function guardUnsaved(action:Void->Void)
	{
		if (!unsavedChanges || curSongName == null)
		{
			action();
			return;
		}
		if (activeNumBox != null) endBoxEdit(true);
		pausePlayback();
		dlgAfter = action;
		dlgGroup.visible = true;
	}

	function closeDialog()
	{
		dlgGroup.visible = false;
		dlgAfter = null;
	}

	function dlgSaveContinue()
	{
		var a = dlgAfter;
		saveKeys();
		closeDialog();
		if (a != null) a();
	}

	function dlgDiscard()
	{
		var a = dlgAfter;
		unsavedChanges = false;
		closeDialog();
		if (a != null) a();
	}

	function makeGroupBtn(grp:FlxGroup, x:Float, y:Float, w:Int, h:Int, text:String, cb:Void->Void):EditorBtn
	{
		var bg = makeUISprite(x, y, w, h, FlxColor.WHITE, grp);
		bg.color = BTN_BASE;
		var lbl = makeUIText(x, y + Math.floor((h - 13) / 2) - 1, w, text, 13, FlxColor.WHITE, grp);
		lbl.alignment = CENTER;
		return new EditorBtn(x, y, w, h, bg, lbl, cb);
	}

	function buildDialog()
	{
		dlgGroup = new FlxGroup();
		add(dlgGroup);

		makeUISprite(0, 0, 1280, 720, FlxColor.BLACK, dlgGroup).alpha = 0.62;
		makeUISprite(399, 247, 482, 186, 0xFF777777, dlgGroup);
		makeUISprite(400, 248, 480, 184, 0xFF1F1F1F, dlgGroup);
		makeUIText(420, 262, 440, 'UNSAVED CHANGES', 20, FlxColor.YELLOW, dlgGroup);
		makeUIText(420, 300, 440, 'Save changes before continuing?', 13, FlxColor.WHITE, dlgGroup);

		dlgBtns.push(makeGroupBtn(dlgGroup, 420, 382, 170, 34, 'Save', dlgSaveContinue));
		dlgBtns.push(makeGroupBtn(dlgGroup, 598, 382, 120, 34, 'Discard', dlgDiscard));
		dlgBtns.push(makeGroupBtn(dlgGroup, 726, 382, 134, 34, 'Cancel', closeDialog));

		dlgGroup.visible = false;
	}

	function updateDialog(mx:Float, my:Float)
	{
		if (FlxG.keys.justPressed.ESCAPE)
		{
			closeDialog();
			return;
		}
		if (FlxG.keys.justPressed.ENTER)
		{
			dlgSaveContinue();
			return;
		}

		var hit:EditorBtn = null;
		for (b in dlgBtns)
		{
			var hover = mx >= b.x && mx < b.x + b.w && my >= b.y && my < b.y + b.h;
			if (hover) hit = b;
			b.bg.color = hover ? BTN_HOVER : BTN_BASE;
		}
		if (FlxG.mouse.justPressed && hit != null) hit.onClick();
	}

	function exitToMenu()
	{
		pausePlayback();
		cleanupAudio();
		cleanupFileRef();
		ClientPrefs.toggleVolumeKeys(true);
		FlxG.mouse.visible = false;
		MusicBeatState.switchState(new MasterEditorMenu());
		FlxG.sound.playMusic(Paths.music('freakyMenu'), 1);
	}

	function notify(msg:String)
	{
		if (statusTxt != null) statusTxt.text = msg;
		statusTimer = 5.0;
	}

	function markDirty()
	{
		unsavedChanges = true;
		kfVer++;
	}
}