package objects;

import backend.animation.PsychAnimationController;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

import objects.StrumNote;

import flixel.animation.FlxAnimation;
import flixel.math.FlxRect;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import openfl.Vector;

using StringTools;

typedef EventNote = {
	strumTime:Float,
	event:String,
	value1:String,
	value2:String
}

typedef NoteSplashData = {
	disabled:Bool,
	texture:String,
	useGlobalShader:Bool,
	useRGBShader:Bool,
	antialiasing:Bool,
	r:FlxColor,
	g:FlxColor,
	b:FlxColor,
	a:Float
}

class Note extends FlxSprite
{
	public static final defaultNoteTypes:Array<String> = [
		'',
		'Alt Animation',
		'Hey!',
		'Hurt Note',
		'GF Sing',
		'No Animation'
	];

	static final _emptyTail:Array<Note> = [];

	public var extraData(get, set):Map<String, Dynamic>;
	var _extraData:Map<String, Dynamic> = null;
	function get_extraData():Map<String, Dynamic>
	{
		if (_extraData == null) _extraData = new Map<String, Dynamic>();
		return _extraData;
	}
	function set_extraData(v:Map<String, Dynamic>):Map<String, Dynamic>
		return _extraData = v;

	@:allow(states.play.NoteManager)
	@:allow(states.PlayState)
	public var _activeIndex:Int = -1;

	public var strumTime:Float = 0;
	public var noteData:Int = 0;

	public var mustPress:Bool = false;
	public var strumLineID:Int = -1;
	public var lineScale:Float = 1;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;

	public var wasGoodHit:Bool = false;
	public var missed:Bool = false;

	public var ignoreNote:Bool = false;
	public var hitByOpponent:Bool = false;
	public var noteWasHit:Bool = false;
	public var prevNote:Note;
	public var nextNote:Note;

	public var spawned:Bool = false;

	public var tail:Array<Note> = _emptyTail;
	public var parent:Note;

	public var blockHit:Bool = false;

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;
	public var noteType(default, set):String = null;

	public var eventName:String = '';
	public var eventLength:Int = 0;
	public var eventVal1:String = '';
	public var eventVal2:String = '';

	public var rgbShader:RGBShaderReference;
	public static var globalRgbShaders:Array<RGBPalette> = [];
	public var inEditor:Bool = false;

	public var animSuffix:String = '';
	public var gfNote:Bool = false;
	public var earlyHitMult:Float = 1;
	public var lateHitMult:Float = 1;
	public var lowPriority:Bool = false;

	public static var SUSTAIN_SIZE:Int = 44;
	public static var swagWidth:Float = 160 * 0.7;
	public static var colArray:Array<String> = ['purple', 'blue', 'green', 'red'];
	public static var defaultNoteSkin(default, never):String = 'noteSkins/NOTE_assets';

	public var noteSplashData(get, set):NoteSplashData;
	var _noteSplashData:NoteSplashData = null;
	function get_noteSplashData():NoteSplashData
	{
		if (_noteSplashData == null)
		{
			_noteSplashData = {
				disabled: false,
				texture: (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) ? PlayState.SONG.splashSkin : null,
				antialiasing: !PlayState.isPixelStage,
				useGlobalShader: false,
				useRGBShader: (PlayState.SONG != null) ? !(PlayState.SONG.disableNoteRGB == true) : true,
				r: -1,
				g: -1,
				b: -1,
				a: ClientPrefs.data.splashAlpha
			};
		}
		return _noteSplashData;
	}
	function set_noteSplashData(v:NoteSplashData):NoteSplashData
		return _noteSplashData = v;

	public inline function hasCustomSplashData():Bool
		return _noteSplashData != null;

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var offsetAngle:Float = 0;
	public var multAlpha:Float = 1;
	public var multSpeed(default, set):Float = 1;
	public static var minMultSpeed:Float = 1.0;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var copyAngle:Bool = true;
	public var copyAlpha:Bool = true;

	public var hitHealth:Float = 0.02;
	public var missHealth:Float = 0.1;
	public var rating:String = 'unknown';
	public var ratingMod:Float = 0;
	public var ratingDisabled:Bool = false;

	public var texture(default, set):String = null;

	public var noAnimation:Bool = false;
	public var noMissAnimation:Bool = false;
	public var hitCausesMiss:Bool = false;
	public var distance:Float = 2000;

	public var hitsoundDisabled:Bool = false;
	public var hitsoundChartEditor:Bool = true;
	public var hitsoundForce:Bool = false;
	public var hitsoundVolume(get, default):Float = 1.0;
	function get_hitsoundVolume():Float
	{
		if (ClientPrefs.data.hitsoundVolume > 0)
			return ClientPrefs.data.hitsoundVolume;
		return hitsoundForce ? hitsoundVolume : 0.0;
	}
	public var hitsound:String = 'hitsound';

	public var lastStrum:StrumNote;
	public var lastSongSpeed:Float = 1;

	public var isSustainEnd:Bool = false;
	public var stepCrochet:Float = 0;
	public var sustainStep:Float = 0;

	var _lastSustainSpeed:Float = -1;
	var _lastSustainFrameH:Float = -1;
	var _clipRect:FlxRect = null;
	var _prevWidth:Float = 0;
	var _hasBaseWidth:Bool = false;
	var _cachedHoldAnim:FlxAnimation = null;
	var _cachedEndAnim:FlxAnimation = null;

	inline function getSustainMode():Int
	{
		if (inEditor || PlayState.SONG == null) return 0;
		var m:Null<Int> = PlayState.SONG.sustainMode;
		if (m != null) return m;
		return PlayState.SONG.vsliceSustains == true ? 2 : 0;
	}

	inline function useVSliceSustain():Bool
		return getSustainMode() > 0;

	public inline function isVSliceSustainActive():Bool
		return useVSliceSustain() && isSustainNote && copyY && !inEditor && parent != null && parent.tail != null && parent.tail.length > 0;

	inline function getStrumHalfSize():Float
		return (PlayState.isPixelStage ? (17 * PlayState.daPixelZoom) : Note.swagWidth) * lineScale * 0.5;

	private function set_multSpeed(value:Float):Float
	{
		if (inEditor && multSpeed != 0 && value > 0)
			resizeByRatio(value / multSpeed);
		else
			_lastSustainSpeed = -1;
		multSpeed = value;
		if (value > 0 && value < minMultSpeed)
			minMultSpeed = Math.max(0.05, value);
		return value;
	}

	public function updateSustainScale(effectiveSpeed:Float):Void
	{
		if (!isSustainNote || isSustainEnd || inEditor) return;
		if (effectiveSpeed <= 0 || !Math.isFinite(effectiveSpeed)) return;
		if (effectiveSpeed == _lastSustainSpeed && frameHeight == _lastSustainFrameH) return;

		var h:Float = frameHeight > 0 ? frameHeight : originalHeight;
		if (h <= 0) return;

		_lastSustainSpeed = effectiveSpeed;
		_lastSustainFrameH = frameHeight;

		var stepMs:Float = sustainStep > 0 ? sustainStep : (stepCrochet > 0 ? stepCrochet : Conductor.stepCrochet);
		var pxLen:Float = 0.45 * stepMs * effectiveSpeed;
		if (!useVSliceSustain()) pxLen += 1.0;
		scale.y = pxLen / h;
		updateHitbox();
	}

	public function resizeByRatio(ratio:Float)
	{
		if (isSustainNote && !isSustainEnd && ratio > 0 && Math.isFinite(ratio))
		{
			scale.y *= ratio;
			updateHitbox();
			_lastSustainSpeed = -1;
		}
	}

	private function set_texture(value:String):String
	{
		if (texture != value) reloadNote(value);
		texture = value;
		return value;
	}

	public function defaultRGB()
	{
		var rgbList:Array<Array<FlxColor>> = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
		var arr:Array<FlxColor> = (rgbList != null && rgbList.length > 0 && noteData >= 0) ? rgbList[noteData % rgbList.length] : null;

		if (arr != null && arr.length >= 3)
		{
			rgbShader.r = arr[0];
			rgbShader.g = arr[1];
			rgbShader.b = arr[2];
		}
		else
		{
			rgbShader.r = 0xFFFF0000;
			rgbShader.g = 0xFF00FF00;
			rgbShader.b = 0xFF0000FF;
		}
	}

	private function set_noteType(value:String):String
	{
		if (noteType == null && (value == null || value.length == 0))
		{
			noteType = value;
			return value;
		}

		if (_noteSplashData != null)
			_noteSplashData.texture = (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) ? PlayState.SONG.splashSkin : null;
		defaultRGB();

		if (noteData > -1 && noteType != value)
		{
			switch (value)
			{
				case 'Hurt Note':
					ignoreNote = mustPress;

					rgbShader.r = 0xFF101010;
					rgbShader.g = 0xFFFF0000;
					rgbShader.b = 0xFF990022;

					noteSplashData.r = 0xFFFF0000;
					noteSplashData.g = 0xFF101010;
					noteSplashData.texture = 'noteSplashes/noteSplashes-electric';

					lowPriority = true;
					missHealth = isSustainNote ? 0.25 : 0.1;
					hitCausesMiss = true;
					hitsound = 'cancelMenu';
					hitsoundChartEditor = false;
				case 'Alt Animation':
					animSuffix = '-alt';
				case 'No Animation':
					noAnimation = true;
					noMissAnimation = true;
				case 'GF Sing':
					gfNote = true;
			}
			if (value != null && value.length > 1) NoteTypesConfig.applyNoteTypeData(this, value);
			if (hitsound != 'hitsound' && hitsoundVolume > 0) Paths.sound(hitsound);
			noteType = value;
		}
		return value;
	}

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		super();

		animation = new PsychAnimationController(this);

		antialiasing = ClientPrefs.data.antialiasing;
		if (createdFrom == null) createdFrom = PlayState.instance;

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		if (!isSustainNote) tail = [];
		this.inEditor = inEditor;
		this.moves = false;

		x += (ClientPrefs.data.middleScroll ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X) + 50;
		y -= 2000;
		this.strumTime = strumTime;
		if (!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		this.noteData = noteData;

		if (noteData > -1)
		{
			rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			if (PlayState.SONG != null && PlayState.SONG.disableNoteRGB) rgbShader.enabled = false;
			texture = '';

			x += swagWidth * noteData;
			if (!isSustainNote && noteData < colArray.length)
			{
				var animToPlay:String = colArray[noteData % colArray.length];
				animation.play(animToPlay + 'Scroll');
			}
		}

		if (prevNote != null)
			prevNote.nextNote = this;

		if (isSustainNote && prevNote != null)
		{
			alpha = 0.6;
			multAlpha = 0.6;
			hitsoundDisabled = true;
			isSustainEnd = true;
			if (ClientPrefs.data.downScroll) flipY = true;

			copyAngle = false;

			animation.play(colArray[noteData % colArray.length] + 'holdend');
			updateHitbox();

			offsetX = getStrumHalfSize() - width * 0.5;
			_prevWidth = width;
			_hasBaseWidth = true;

			if (prevNote.isSustainNote)
			{
				prevNote.isSustainEnd = false;
				var prevW:Float = prevNote.width;
				prevNote.animation.play(colArray[prevNote.noteData % colArray.length] + 'hold');
				prevNote.updateHitbox();
				prevNote.offsetX += (prevW - prevNote.width) * 0.5;
				prevNote._prevWidth = prevNote.width;

				if (inEditor)
				{
					prevNote.scale.y *= Conductor.stepCrochet / 100 * 1.05;
					if (createdFrom != null && createdFrom.songSpeed != null) prevNote.scale.y *= createdFrom.songSpeed;

					if (PlayState.isPixelStage)
					{
						prevNote.scale.y *= 1.19;
						prevNote.scale.y *= (6 / height);
					}
					prevNote.updateHitbox();
				}
			}

			if (PlayState.isPixelStage)
			{
				scale.y = PlayState.daPixelZoom;
				updateHitbox();
			}
			earlyHitMult = 0;
		}
		else if (!isSustainNote)
		{
			centerOffsets();
			centerOrigin();
		}
		x += offsetX;
	}

	public static function initializeGlobalRGBShader(noteData:Int)
	{
		if (globalRgbShaders[noteData] == null)
		{
			var newRGB:RGBPalette = new RGBPalette();
			var rgbList:Array<Array<FlxColor>> = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
			var arr:Array<FlxColor> = (rgbList != null && rgbList.length > 0 && noteData >= 0) ? rgbList[noteData % rgbList.length] : null;

			if (arr != null && arr.length >= 3)
			{
				newRGB.r = arr[0];
				newRGB.g = arr[1];
				newRGB.b = arr[2];
			}
			else
			{
				newRGB.r = 0xFFFF0000;
				newRGB.g = 0xFF00FF00;
				newRGB.b = 0xFF0000FF;
			}

			globalRgbShaders[noteData] = newRGB;
		}
		return globalRgbShaders[noteData];
	}

	static var _skinExistsCache:Map<String, Bool> = new Map<String, Bool>();
	static var _skinExistsMod:String = null;
	static var _cachedNoteSkinPref:String = null;
	static var _cachedNoteSkinPostfix:String = '';

	public var originalHeight:Float = 6;
	public var correctionOffset:Float = 0;

	public function reloadNote(texture:String = '', postfix:String = '')
	{
		if (texture == null) texture = '';
		if (postfix == null) postfix = '';

		var skin:String = texture + postfix;
		if (texture.length < 1)
		{
			skin = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
			if (skin == null || skin.length < 1)
				skin = defaultNoteSkin + postfix;
		}
		else rgbShader.enabled = false;

		var animName:String = (animation.curAnim != null) ? animation.curAnim.name : null;

		var skinPixel:String = skin;
		var lastScaleY:Float = scale.y;
		var skinPostfix:String = getNoteSkinPostfix();
		if (skinPostfix.length > 0)
		{
			#if MODS_ALLOWED
			if (_skinExistsMod != Mods.currentModDirectory)
			{
				_skinExistsMod = Mods.currentModDirectory;
				_skinExistsCache.clear();
			}
			#end
			var customSkin:String = skin + skinPostfix;
			var path:String = PlayState.isPixelStage ? 'pixelUI/' : '';
			var checkPath:String = 'images/' + path + customSkin + '.png';
			var exists:Null<Bool> = _skinExistsCache.get(checkPath);
			if (exists == null)
			{
				exists = Paths.fileExists(checkPath, IMAGE);
				_skinExistsCache.set(checkPath, exists);
			}
			if (exists) skin = customSkin;
			else skinPostfix = '';
		}

		_cachedHoldAnim = null;
		_cachedEndAnim = null;

		if (PlayState.isPixelStage)
		{
			if (isSustainNote)
			{
				var graphic = Paths.image('pixelUI/' + skinPixel + 'ENDS' + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 2));
				originalHeight = graphic.height / 2;
			}
			else
			{
				var graphic = Paths.image('pixelUI/' + skinPixel + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 5));
			}
			setGraphicSize(Std.int(width * PlayState.daPixelZoom));
			loadPixelNoteAnims();
			antialiasing = false;
		}
		else
		{
			frames = Paths.getSparrowAtlas(skin);
			loadNoteAnims();
			if (!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}

		if (animName != null)
			animation.play(animName, true);

		if (lineScale != 1)
		{
			scale.x *= lineScale;
			if (!isSustainNote || isSustainEnd)
				scale.y *= lineScale;
		}

		if (isSustainNote)
		{
			if (isSustainEnd)
				scale.y = scale.x;
			else if (inEditor)
				scale.y = lastScaleY;
			else
				_lastSustainSpeed = -1;
		}

		updateHitbox();

		if (isSustainNote)
		{
			if (_hasBaseWidth)
				offsetX += (_prevWidth - width) * 0.5;
			_prevWidth = width;
			_hasBaseWidth = true;
		}
	}

	public static function getNoteSkinPostfix():String
	{
		var pref:String = ClientPrefs.data.noteSkin;
		if (pref == _cachedNoteSkinPref) return _cachedNoteSkinPostfix;
		_cachedNoteSkinPref = pref;
		if (pref != null && pref != ClientPrefs.defaultData.noteSkin)
			_cachedNoteSkinPostfix = '-' + pref.trim().toLowerCase().replace(' ', '_');
		else
			_cachedNoteSkinPostfix = '';
		return _cachedNoteSkinPostfix;
	}

	function loadNoteAnims()
	{
		if (colArray[noteData] == null)
			return;

		var col:String = colArray[noteData];
		if (isSustainNote)
		{
			if (noteData == 0) attemptToAddAnimationByPrefix('purpleholdend', 'pruple end hold', 24, true);
			addByPrefixCached(col + 'holdend', col + ' hold end', 24, true);
			addByPrefixCached(col + 'hold', col + ' hold piece', 24, true);
			_cachedHoldAnim = animation.getByName(col + 'hold');
			_cachedEndAnim = animation.getByName(col + 'holdend');
		}
		else addByPrefixCached(col + 'Scroll', col + '0', 30, true);

		setGraphicSize(Std.int(width * 0.7));
		updateHitbox();
	}

	function loadPixelNoteAnims()
	{
		if (colArray[noteData] == null)
			return;

		var col:String = colArray[noteData];
		if (isSustainNote)
		{
			animation.add(col + 'holdend', [noteData + 4], 24, true);
			animation.add(col + 'hold', [noteData], 24, true);
			_cachedHoldAnim = animation.getByName(col + 'hold');
			_cachedEndAnim = animation.getByName(col + 'holdend');
		}
		else animation.add(col + 'Scroll', [noteData + 4], 24, true);
	}

	function attemptToAddAnimationByPrefix(name:String, prefix:String, framerate:Float = 24, doLoop:Bool = true)
		addByPrefixCached(name, prefix, framerate, doLoop, true);

	static var _prefixCache:haxe.ds.ObjectMap<flixel.graphics.frames.FlxFramesCollection, Map<String, Array<Int>>> = new haxe.ds.ObjectMap();
	static var _prefixCacheCount:Int = 0;

	function addByPrefixCached(name:String, prefix:String, frameRate:Float = 24, looped:Bool = true, silent:Bool = false):Void
	{
		if (frames == null) return;
		var map = _prefixCache.get(frames);
		if (map == null)
		{
			if (_prefixCacheCount >= 16)
			{
				_prefixCache = new haxe.ds.ObjectMap();
				_prefixCacheCount = 0;
			}
			map = new Map<String, Array<Int>>();
			_prefixCache.set(frames, map);
			_prefixCacheCount++;
		}

		var indices:Array<Int> = map.get(prefix);
		if (indices != null)
		{
			if (indices.length > 0)
				animation.add(name, indices, frameRate, looped);
			return;
		}

		if (silent)
		{
			var animFrames:Array<FlxFrame> = [];
			@:privateAccess
			animation.findByPrefix(animFrames, prefix);
			if (animFrames.length < 1)
			{
				map.set(prefix, []);
				return;
			}
		}

		animation.addByPrefix(name, prefix, frameRate, looped);
		var created = animation.getByName(name);
		map.set(prefix, created != null ? created.frames.copy() : []);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (mustPress)
		{
			canBeHit = (strumTime > Conductor.songPosition - (Conductor.safeZoneOffset * lateHitMult) &&
						strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult));

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (!wasGoodHit && strumTime <= Conductor.songPosition)
			{
				if (!isSustainNote || (!ignoreNote && ((prevNote != null && prevNote.wasGoodHit) || (parent != null && parent.wasGoodHit))))
					wasGoodHit = true;
			}
		}

		if (tooLate && !inEditor && alpha > 0.3)
			alpha = 0.3;
	}

	override public function destroy()
	{
		if (prevNote != null && prevNote != this && prevNote.nextNote == this)
			prevNote.nextNote = null;
		if (nextNote != null && nextNote != this && nextNote.prevNote == this && !nextNote.isSustainNote)
			nextNote.prevNote = null;

		if (isSustainNote)
		{
			var p:Note = parent;
			if (p != null && p.tail != null && p.tail != _emptyTail)
			{
				var anyAlive:Bool = false;
				for (seg in p.tail)
				{
					if (seg != null && seg != this && seg.exists && seg.alive && seg.parent != null)
					{
						anyAlive = true;
						break;
					}
				}
				if (!anyAlive)
				{
					p.tail.resize(0);
					p.tail = _emptyTail;
					p._meshLeader = null;
				}
			}
			tail = null;
		}
		else if (tail != null && tail != _emptyTail)
		{
			var anyAlive:Bool = false;
			for (seg in tail)
			{
				if (seg != null && seg.exists && seg.alive && seg.parent != null)
				{
					anyAlive = true;
					break;
				}
			}
			if (!anyAlive)
			{
				tail.resize(0);
				tail = _emptyTail;
			}
		}

		prevNote = null;
		nextNote = null;
		parent = null;
		if (_extraData != null)
		{
			_extraData.clear();
			_extraData = null;
		}
		_noteSplashData = null;
		_cachedHoldAnim = null;
		_cachedEndAnim = null;
		_clipRect = null;
		_meshLeader = null;
		rgbShader = null;
		lastStrum = null;
		super.destroy();
	}

	public function followStrumNote(myStrum:StrumNote, fakeCrochet:Float, songSpeed:Float = 1)
	{
		lastStrum = myStrum;
		lastSongSpeed = songSpeed;

		var effectiveSpeed:Float = songSpeed * multSpeed;
		distance = 0.45 * (Conductor.songPosition - strumTime) * effectiveSpeed;
		if (!myStrum.downScroll) distance *= -1;

		if (copyAlpha)
			alpha = myStrum.alpha * multAlpha;

		if (isSustainNote && !isSustainEnd && !isVSliceSustainActive())
			updateSustainScale(effectiveSpeed);

		if (copyAngle)
			angle = myStrum.direction - 90 + myStrum.angle + offsetAngle;

		if (copyX)
			x = myStrum.x + offsetX + myStrum.directionCos * distance;

		if (copyY)
		{
			if (isSustainNote)
			{
				flipY = myStrum.downScroll;
				var baseY:Float = myStrum.y + offsetY + correctionOffset + getStrumHalfSize() + myStrum.directionSin * distance;
				y = myStrum.downScroll ? (baseY - height) : baseY;
			}
			else
			{
				y = myStrum.y + offsetY + correctionOffset + myStrum.directionSin * distance;
			}
		}
	}

	public function clipToStrumNote(myStrum:StrumNote)
	{
		if (isVSliceSustainActive())
			return;
		if (!isSustainNote || myStrum == null || !myStrum.sustainReduce)
		{
			if (clipRect != null) clipRect = null;
			return;
		}
		if (scale.x == 0 || scale.y == 0 || frameWidth <= 0 || frameHeight <= 0) return;

		var hitReady:Bool = wasGoodHit
			|| (prevNote != null && prevNote.wasGoodHit && !canBeHit)
			|| (parent != null && parent.wasGoodHit && !canBeHit);

		if (!(mustPress || !ignoreNote) || !hitReady)
		{
			if (clipRect != null) clipRect = null;
			return;
		}

		var center:Float = myStrum.y + offsetY + correctionOffset + getStrumHalfSize();
		var absScaleY:Float = Math.abs(scale.y);
		if (_clipRect == null) _clipRect = new FlxRect();

		if (myStrum.downScroll)
		{
			if (y + height >= center)
			{
				var h:Float = FlxMath.bound((center - y) / absScaleY, 0, frameHeight);
				_clipRect.set(0, frameHeight - h, frameWidth, h);
				clipRect = _clipRect;
			}
			else if (clipRect != null)
				clipRect = null;
		}
		else
		{
			if (y <= center)
			{
				var cutY:Float = FlxMath.bound((center - y) / absScaleY, 0, frameHeight);
				_clipRect.set(0, cutY, frameWidth, frameHeight - cutY);
				clipRect = _clipRect;
			}
			else if (clipRect != null)
				clipRect = null;
		}
	}

	static var _meshVerts:Vector<Float> = new Vector<Float>(0, false);
	static var _meshUVs:Vector<Float> = new Vector<Float>(0, false);
	static var _meshIdx:Vector<Int> = new Vector<Int>(0, false);
	static var _meshQuads:Int = 0;

	static function meshPushQuad(dirX:Float, dirY:Float, perpX:Float, perpY:Float, leftX:Float, rightX:Float, d0:Float, d1:Float,
		angle:FlxFrameAngle, u0:Float, v0:Float, u1:Float, v1:Float, sf:Float, ef:Float):Void
	{
		var q:Int = _meshQuads++;
		var vo:Int = q * 8;
		var io:Int = q * 6;
		var vb:Int = q * 4;
		if (_meshVerts.length < vo + 8)
		{
			_meshVerts.length = vo + 8;
			_meshUVs.length = vo + 8;
			_meshIdx.length = io + 6;
		}

		_meshVerts[vo]     = dirX * d0 + perpX * leftX;
		_meshVerts[vo + 1] = dirY * d0 + perpY * leftX;
		_meshVerts[vo + 2] = dirX * d0 + perpX * rightX;
		_meshVerts[vo + 3] = dirY * d0 + perpY * rightX;
		_meshVerts[vo + 4] = dirX * d1 + perpX * leftX;
		_meshVerts[vo + 5] = dirY * d1 + perpY * leftX;
		_meshVerts[vo + 6] = dirX * d1 + perpX * rightX;
		_meshVerts[vo + 7] = dirY * d1 + perpY * rightX;

		if (angle == FlxFrameAngle.ANGLE_NEG_90)
		{
			var us:Float = u1 - (u1 - u0) * sf;
			var ue:Float = u1 - (u1 - u0) * ef;
			_meshUVs[vo]     = us; _meshUVs[vo + 1] = v0;
			_meshUVs[vo + 2] = us; _meshUVs[vo + 3] = v1;
			_meshUVs[vo + 4] = ue; _meshUVs[vo + 5] = v0;
			_meshUVs[vo + 6] = ue; _meshUVs[vo + 7] = v1;
		}
		else if (angle == FlxFrameAngle.ANGLE_90)
		{
			var us:Float = u0 + (u1 - u0) * sf;
			var ue:Float = u0 + (u1 - u0) * ef;
			_meshUVs[vo]     = us; _meshUVs[vo + 1] = v1;
			_meshUVs[vo + 2] = us; _meshUVs[vo + 3] = v0;
			_meshUVs[vo + 4] = ue; _meshUVs[vo + 5] = v1;
			_meshUVs[vo + 6] = ue; _meshUVs[vo + 7] = v0;
		}
		else
		{
			var vs:Float = v0 + (v1 - v0) * sf;
			var ve:Float = v0 + (v1 - v0) * ef;
			_meshUVs[vo]     = u0; _meshUVs[vo + 1] = vs;
			_meshUVs[vo + 2] = u1; _meshUVs[vo + 3] = vs;
			_meshUVs[vo + 4] = u0; _meshUVs[vo + 5] = ve;
			_meshUVs[vo + 6] = u1; _meshUVs[vo + 7] = ve;
		}

		_meshIdx[io]     = vb;     _meshIdx[io + 1] = vb + 1; _meshIdx[io + 2] = vb + 2;
		_meshIdx[io + 3] = vb + 1; _meshIdx[io + 4] = vb + 3; _meshIdx[io + 5] = vb + 2;
	}

	var _meshLeaderTick:Int = -1;
	var _meshLeader:Note = null;

	function isSustainMeshLeader():Bool
	{
		var p:Note = parent;
		var tick:Int = FlxG.game.ticks;
		if (p._meshLeaderTick != tick || p._meshLeader == null || !p._meshLeader.exists || !p._meshLeader.alive)
		{
			p._meshLeaderTick = tick;
			p._meshLeader = findSustainMeshLeader(p.tail);
		}
		return p._meshLeader == this;
	}

	static function findSustainMeshLeader(tail:Array<Note>):Note
	{
		var lastIdx:Int = tail.length - 1;
		for (i in 0...tail.length)
		{
			var n:Note = tail[i];
			if (n == null || !n.exists || !n.alive || !n.spawned)
				continue;

			if (i < lastIdx && n.wasGoodHit)
			{
				var next:Note = tail[i + 1];
				if (next != null && next.exists && next.alive && next.spawned && Conductor.songPosition >= next.strumTime)
					continue;
			}

			return n;
		}
		return null;
	}

	static var _tiledHoldKey:String = null;
	static var _tiledHoldGraphic:FlxGraphic = null;
	static var _tiledHoldMissing:Bool = false;
	static var _tiledColU0:Array<Float> = null;
	static var _tiledColU1:Array<Float> = null;
	static var _tiledColW:Array<Float> = null;
	static var _tiledColCapV1:Array<Float> = null;
	static var _tiledColCapH:Array<Float> = null;

	function canUseTiledHoldSheet():Bool
	{
		if (PlayState.isPixelStage) return false;
		if (noteType == 'Hurt Note') return false;
		if (texture != null && texture.length > 0 && texture != defaultNoteSkin && texture != 'NOTE_assets') return false;
		if (PlayState.SONG != null && PlayState.SONG.arrowSkin != null && PlayState.SONG.arrowSkin.length > 0
			&& PlayState.SONG.arrowSkin != defaultNoteSkin && PlayState.SONG.arrowSkin != 'NOTE_assets')
			return false;
		return true;
	}

	static function loadTiledGraphicByKey(key:String):FlxGraphic
	{
		var gfx:FlxGraphic = Paths.image(key, null, true);
		return (gfx != null && !gfx.isDestroyed && gfx.bitmap != null && gfx.width > 0 && gfx.height > 0) ? gfx : null;
	}

	static function detectTiledHoldLayout(gfx:FlxGraphic, usedKey:String):Void
	{
		var texW:Int = gfx.width;
		var texH:Int = gfx.height;
		_tiledColU0 = [for (_ in 0...8) 0.0];
		_tiledColU1 = [for (_ in 0...8) 0.0];
		_tiledColW = [for (_ in 0...8) 0.0];
		_tiledColCapV1 = [for (_ in 0...8) 0.0];
		_tiledColCapH = [for (_ in 0...8) 0.0];

		var bm:openfl.display.BitmapData = gfx.bitmap;
		var tempBm:openfl.display.BitmapData = null;
		var readable:Bool = (bm != null && bm.readable && bm.image != null && bm.image.data != null);

		if (!readable)
		{
			#if sys
			var candidates:Array<String> = [];
			if (gfx.key != null) candidates.push(gfx.key);
			#if MODS_ALLOWED
			candidates.push(Paths.modFolders('images/' + usedKey + '.png'));
			#end
			candidates.push(Paths.getSharedPath('images/' + usedKey + '.png'));
			candidates.push(Paths.getPath('images/' + usedKey + '.png', IMAGE));

			for (p in candidates)
			{
				if (p != null && sys.FileSystem.exists(p))
				{
					tempBm = openfl.display.BitmapData.fromFile(p);
					if (tempBm != null && tempBm.readable && tempBm.image != null && tempBm.image.data != null)
					{
						bm = tempBm;
						readable = true;
						break;
					}
					if (tempBm != null)
					{
						tempBm.dispose();
						tempBm = null;
					}
				}
			}
			#end
			if (!readable && gfx.key != null && openfl.utils.Assets.exists(gfx.key, openfl.utils.AssetType.IMAGE))
			{
				tempBm = openfl.utils.Assets.getBitmapData(gfx.key, false);
				if (tempBm != null && tempBm.readable && tempBm.image != null && tempBm.image.data != null)
				{
					bm = tempBm;
					readable = true;
				}
				else if (tempBm != null)
				{
					tempBm.dispose();
					tempBm = null;
				}
			}
		}

		var colW:Float = texW / 8.0;
		var minColW:Float = Math.max(4.0, colW * 0.4);
		var xStarts:Array<Int> = [];
		var xEnds:Array<Int> = [];

		if (readable)
		{
			var scanH:Int = Std.int(Math.max(1, Math.floor(texH * 0.6)));
			var inRun:Bool = false;
			var runStart:Int = 0;
			for (x in 0...texW)
			{
				var opaque:Bool = false;
				for (y in 0...scanH)
				{
					if (((bm.getPixel32(x, y) >>> 24) & 0xFF) > 16)
					{
						opaque = true;
						break;
					}
				}
				if (opaque && !inRun)
				{
					inRun = true;
					runStart = x;
				}
				else if (!opaque && inRun)
				{
					inRun = false;
					xStarts.push(runStart);
					xEnds.push(x - 1);
				}
			}
			if (inRun)
			{
				xStarts.push(runStart);
				xEnds.push(texW - 1);
			}
		}

		var validRuns:Bool = (xStarts.length == 8);
		if (validRuns)
		{
			for (i in 0...8)
			{
				var w:Float = xEnds[i] - xStarts[i] + 1;
				if (w < minColW || w > colW * 1.35)
				{
					validRuns = false;
					break;
				}
			}
		}

		if (!validRuns)
		{
			xStarts = [];
			xEnds = [];
			var scanH:Int = Std.int(Math.max(1, Math.floor(texH * 0.6)));
			for (i in 0...8)
			{
				var origSx:Int = Math.floor(i * colW);
				var origEx:Int = Math.floor((i + 1) * colW) - 1;
				var sx:Int = origSx;
				var ex:Int = origEx;

				if (readable)
				{
					var foundL:Bool = false;
					while (sx < ex)
					{
						for (y in 0...scanH)
							if (((bm.getPixel32(sx, y) >>> 24) & 0xFF) > 16) { foundL = true; break; }
						if (foundL) break;
						sx++;
					}
					var foundR:Bool = false;
					while (ex > sx)
					{
						for (y in 0...scanH)
							if (((bm.getPixel32(ex, y) >>> 24) & 0xFF) > 16) { foundR = true; break; }
						if (foundR) break;
						ex--;
					}
					if (!foundL || !foundR || (ex - sx + 1) < minColW)
					{
						sx = origSx + 1;
						ex = origEx - 1;
					}
				}
				else
				{
					sx = origSx + 1;
					ex = origEx - 1;
				}

				if (ex <= sx)
				{
					sx = origSx;
					ex = origEx;
				}
				xStarts.push(sx);
				xEnds.push(ex);
			}
		}

		for (i in 0...8)
		{
			var sx:Int = xStarts[i];
			var ex:Int = xEnds[i];
			_tiledColW[i] = Math.max(4.0, ex - sx + 1);
			_tiledColU0[i] = (sx + 0.5) / texW;
			_tiledColU1[i] = (ex + 0.5) / texW;

			var capH:Float = Math.floor(texH * 0.78);
			if (i % 2 == 1 && readable)
			{
				var seenOpaque:Bool = false;
				var lastOpaqueY:Int = 0;
				var foundGap:Bool = false;
				for (y in 0...texH)
				{
					var rowOpaque:Bool = false;
					var x:Int = sx;
					while (x <= ex)
					{
						if (((bm.getPixel32(x, y) >>> 24) & 0xFF) > 16)
						{
							rowOpaque = true;
							break;
						}
						x++;
					}
					if (rowOpaque)
					{
						seenOpaque = true;
						lastOpaqueY = y;
					}
					else if (seenOpaque && y > texH * 0.25)
					{
						capH = lastOpaqueY + 1;
						foundGap = true;
						break;
					}
				}
				if (!foundGap && seenOpaque && lastOpaqueY + 1 >= texH * 0.25)
					capH = lastOpaqueY + 1;
			}
			_tiledColCapH[i] = Math.max(4.0, capH);
			_tiledColCapV1[i] = Math.min(texH, _tiledColCapH[i]) / texH;
		}

		if (tempBm != null)
			tempBm.dispose();
	}

	static function getTiledHoldGraphic():FlxGraphic
	{
		var postfix:String = getNoteSkinPostfix();
		var wantKey:String = 'noteSkins/NOTE_hold_assets' + postfix;
		if (_tiledHoldKey == wantKey)
		{
			if (_tiledHoldMissing) return null;
			if (_tiledHoldGraphic != null && !_tiledHoldGraphic.isDestroyed && _tiledHoldGraphic.bitmap != null)
				return _tiledHoldGraphic;
		}

		_tiledHoldKey = wantKey;
		_tiledHoldGraphic = null;
		_tiledHoldMissing = true;

		var gfx:FlxGraphic = null;
		var usedKey:String = null;

		if (postfix.length > 0 && Paths.fileExists('images/' + wantKey + '.png', IMAGE))
		{
			gfx = loadTiledGraphicByKey(wantKey);
			usedKey = wantKey;
		}
		if (gfx == null)
		{
			gfx = loadTiledGraphicByKey('noteSkins/NOTE_hold_assets');
			if (gfx != null) usedKey = 'noteSkins/NOTE_hold_assets';
		}
		if (gfx == null)
		{
			gfx = loadTiledGraphicByKey('NOTE_hold_assets');
			if (gfx != null) usedKey = 'NOTE_hold_assets';
		}
		if (gfx == null)
			return null;

		_tiledHoldGraphic = gfx;
		_tiledHoldMissing = false;
		detectTiledHoldLayout(gfx, usedKey);
		return gfx;
	}

	public static function precacheTiledHoldGraphic():Void
	{
		if (PlayState.isPixelStage || PlayState.SONG == null) return;
		var mode:Int = PlayState.SONG.sustainMode != null ? PlayState.SONG.sustainMode : (PlayState.SONG.vsliceSustains == true ? 2 : 0);
		if (mode != 2) return;
		var arrowSkin:String = PlayState.SONG.arrowSkin;
		if (arrowSkin != null && arrowSkin.length > 0 && arrowSkin != defaultNoteSkin && arrowSkin != 'NOTE_assets')
			return;
		getTiledHoldGraphic();
	}

	public static inline function getCachedTiledHoldGraphic():FlxGraphic
		return _tiledHoldGraphic;

	public static function clearTiledHoldCache():Void
	{
		_tiledHoldKey = null;
		_tiledHoldGraphic = null;
		_tiledHoldMissing = false;
		_tiledColU0 = null;
		_tiledColU1 = null;
		_tiledColW = null;
		_tiledColCapV1 = null;
		_tiledColCapH = null;
		_skinExistsCache.clear();
		_skinExistsMod = null;
		_prefixCache = new haxe.ds.ObjectMap();
		_prefixCacheCount = 0;
		minMultSpeed = 1.0;
	}

	override public function draw():Void
	{
		if (!isVSliceSustainActive())
		{
			super.draw();
			return;
		}

		if (alpha <= 0 || !visible || lastStrum == null || graphic == null || frames == null || noteData < 0)
			return;

		if (!isSustainMeshLeader())
			return;

		drawSustainMesh();
	}

	function drawSustainMesh():Void
	{
		var tail:Array<Note> = parent.tail;
		var lastSeg:Note = tail[tail.length - 1];
		if (lastSeg == null)
			return;

		var pxPerMs:Float = 0.45 * lastSongSpeed * multSpeed;
		if (pxPerMs <= 0 || !Math.isFinite(pxPerMs))
			return;

		var mode:Int = getSustainMode();
		var stretched:Bool = mode == 1;
		var scaleX:Float = Math.abs(scale.x);

		var drawGraphic:FlxGraphic = graphic;
		var drawShader = shader;

		var holdAngle:FlxFrameAngle = FlxFrameAngle.ANGLE_0;
		var endAngle:FlxFrameAngle = FlxFrameAngle.ANGLE_0;
		var holdLeft:Float = 0;
		var holdRight:Float = 0;
		var endLeft:Float = 0;
		var endRight:Float = 0;
		var hU0:Float = 0;
		var hV0:Float = 0;
		var hU1:Float = 0;
		var hV1:Float = 0;
		var eU0:Float = 0;
		var eV0:Float = 0;
		var eU1:Float = 0;
		var eV1:Float = 0;
		var tileLen:Float = 1;
		var endCapLen:Float = 1;

		var tiledSheet:FlxGraphic = (mode == 2 && canUseTiledHoldSheet()) ? getTiledHoldGraphic() : null;

		if (tiledSheet != null && _tiledColU0 != null)
		{
			drawGraphic = tiledSheet;
			if (rgbShader != null && rgbShader.parent != null && drawShader == rgbShader.parent.shader)
				drawShader = null;

			var texH:Float = tiledSheet.height;
			if (tiledSheet.width <= 0 || texH <= 0)
				return;

			var bodyCol:Int = (noteData % 4) * 2;
			var endCol:Int = bodyCol + 1;
			var capH:Float = _tiledColCapH[endCol];

			var bodyHalfW:Float = (_tiledColW[bodyCol] * scaleX) * 0.5;
			var endHalfW:Float = (_tiledColW[endCol] * scaleX) * 0.5;
			holdLeft = -bodyHalfW;
			holdRight = bodyHalfW;
			endLeft = -endHalfW;
			endRight = endHalfW;

			hU0 = _tiledColU0[bodyCol];
			hU1 = _tiledColU1[bodyCol];
			hV0 = 0.5 / texH;
			hV1 = (texH - 0.5) / texH;

			eU0 = _tiledColU0[endCol];
			eU1 = _tiledColU1[endCol];
			eV0 = 0.5 / texH;
			eV1 = _tiledColCapV1[endCol];

			tileLen = Math.max(1.0, (texH - 1.0) * scaleX);
			endCapLen = Math.max(1.0, (capH - 0.5) * scaleX);
		}
		else
		{
			var holdAnim = _cachedHoldAnim;
			var endAnim = _cachedEndAnim;
			if (holdAnim == null || endAnim == null)
			{
				var col:String = colArray[noteData % colArray.length];
				holdAnim = _cachedHoldAnim = animation.getByName(col + 'hold');
				endAnim = _cachedEndAnim = animation.getByName(col + 'holdend');
				if (holdAnim == null || endAnim == null)
				{
					super.draw();
					return;
				}
			}

			@:privateAccess var holdFrames:Array<Int> = holdAnim.frames;
			@:privateAccess var endFrames:Array<Int> = endAnim.frames;
			if (holdFrames == null || endFrames == null || holdFrames.length == 0 || endFrames.length == 0)
			{
				super.draw();
				return;
			}

			var songSec:Float = Conductor.songPosition > 0 ? Conductor.songPosition * 0.001 : 0.0;
			var holdIdx:Int = (holdFrames.length > 1)
				? holdFrames[Std.int(songSec * holdAnim.frameRate) % holdFrames.length]
				: holdFrames[0];
			var endIdx:Int = (endFrames.length > 1)
				? endFrames[Std.int(songSec * endAnim.frameRate) % endFrames.length]
				: endFrames[0];

			var holdFrame:FlxFrame = frames.frames[holdIdx];
			var endFrame:FlxFrame = frames.frames[endIdx];
			if (holdFrame == null || endFrame == null)
				return;

			holdAngle = holdFrame.angle;
			endAngle = endFrame.angle;
			var holdRotated:Bool = holdAngle != FlxFrameAngle.ANGLE_0;
			var endRotated:Bool = endAngle != FlxFrameAngle.ANGLE_0;
			var holdW:Float = holdRotated ? holdFrame.frame.height : holdFrame.frame.width;
			var holdH:Float = holdRotated ? holdFrame.frame.width : holdFrame.frame.height;
			var endW:Float = endRotated ? endFrame.frame.height : endFrame.frame.width;
			var endH:Float = endRotated ? endFrame.frame.width : endFrame.frame.height;

			var holdSrcW:Float = holdFrame.sourceSize.x > 0 ? holdFrame.sourceSize.x : holdW;
			holdLeft = (holdFrame.offset.x - holdSrcW * 0.5) * scaleX;
			holdRight = holdLeft + holdW * scaleX;

			var endSrcW:Float = endFrame.sourceSize.x > 0 ? endFrame.sourceSize.x : endW;
			endLeft = (endFrame.offset.x - endSrcW * 0.5) * scaleX;
			endRight = endLeft + endW * scaleX;

			var texW:Float = graphic.width;
			var texH:Float = graphic.height;

			hU0 = holdFrame.uv.x;
			hV0 = holdFrame.uv.y;
			hU1 = holdFrame.uv.width;
			hV1 = holdFrame.uv.height;
			var holdLenPad:Float = 0.0;
			if (!PlayState.isPixelStage && texW > 0 && texH > 0)
			{
				holdLenPad = holdH > 8 ? 1.0 : (holdH > 4 ? 0.5 : 0.0);
				if (holdRotated)
				{
					hU0 += holdLenPad / texW;
					hU1 -= holdLenPad / texW;
				}
				else
				{
					hV0 += holdLenPad / texH;
					hV1 -= holdLenPad / texH;
				}
			}

			eU0 = endFrame.uv.x;
			eV0 = endFrame.uv.y;
			eU1 = endFrame.uv.width;
			eV1 = endFrame.uv.height;
			var endSeamPad:Float = 0.0;
			if (!PlayState.isPixelStage && texW > 0 && texH > 0)
			{
				endSeamPad = endH > 6 ? 1.0 : 0.0;
				if (endAngle == FlxFrameAngle.ANGLE_NEG_90)
					eU1 -= endSeamPad / texW;
				else if (endAngle == FlxFrameAngle.ANGLE_90)
					eU0 += endSeamPad / texW;
				else
					eV0 += endSeamPad / texH;
			}

			tileLen = Math.max(1.0, (holdH - holdLenPad * 2.0) * scaleX);
			endCapLen = Math.max(1.0, (endH - endSeamPad) * scaleX);
		}

		var parentHit:Bool = (prevNote != null && prevNote.wasGoodHit) || (parent != null && parent.wasGoodHit && !parent.missed);
		var shouldClip:Bool = (mustPress || !ignoreNote) && (wasGoodHit || (parentHit && !canBeHit && !tooLate && !missed));
		var dStart:Float = shouldClip
			? Math.max(0, (parent.strumTime - Conductor.songPosition) * pxPerMs)
			: (strumTime - Conductor.songPosition) * pxPerMs;
		var dBodyEnd:Float = (lastSeg.strumTime - Conductor.songPosition) * pxPerMs;
		var dTip:Float = dBodyEnd + endCapLen;

		if (dStart >= dTip)
			return;

		var scrollSign:Float = lastStrum.downScroll ? -1.0 : 1.0;
		var dirX:Float = lastStrum.directionCos * scrollSign;
		var dirY:Float = lastStrum.directionSin * scrollSign;
		var perpX:Float = lastStrum.directionSin;
		var perpY:Float = -lastStrum.directionCos;

		var fullBodyLen:Float = (lastSeg.strumTime - parent.strumTime) * pxPerMs;
		if (!stretched && fullBodyLen > 0)
		{
			var tileCount:Int = Std.int(Math.max(1, Math.round(fullBodyLen / tileLen)));
			if (tileCount > 400) tileCount = 400;
			tileLen = fullBodyLen / tileCount;
		}

		var visLimit:Float = Math.max(FlxG.width, FlxG.height) * 1.5 + tileLen;
		var bodyA:Float = stretched ? dStart : Math.max(dStart, -visLimit);
		var bodyB:Float = stretched ? dBodyEnd : Math.min(dBodyEnd, visLimit);
		var hasBody:Bool = bodyB > bodyA + 0.01;

		var est:Int = stretched ? 3 : ((hasBody ? Std.int((bodyB - bodyA) / tileLen) + 4 : 0) + 1);
		if (_meshVerts.length < est * 8)
		{
			_meshVerts.length = est * 8;
			_meshUVs.length = est * 8;
			_meshIdx.length = est * 6;
		}
		_meshQuads = 0;

		if (hasBody)
		{
			if (stretched)
				meshPushQuad(dirX, dirY, perpX, perpY, holdLeft, holdRight, bodyA, bodyB, holdAngle, hU0, hV0, hU1, hV1, 0, 1);
			else
			{
				var anchor:Float = (parent.strumTime - Conductor.songPosition) * pxPerMs;
				var k:Int = Math.floor((bodyA - anchor) / tileLen + 1e-5);
				var k1:Int = Math.ceil((bodyB - anchor) / tileLen - 1e-5) - 1;
				while (k <= k1)
				{
					var t0:Float = anchor + k * tileLen;
					var t1:Float = anchor + (k + 1) * tileLen;
					var d0:Float = t0 < bodyA ? bodyA : t0;
					var d1:Float = t1 > bodyB ? bodyB : t1;
					if (d1 - d0 > 0.01)
					{
						var sf:Float = FlxMath.bound((d0 - t0) / tileLen, 0, 1);
						var ef:Float = FlxMath.bound((d1 - t0) / tileLen, 0, 1);
						meshPushQuad(dirX, dirY, perpX, perpY, holdLeft, holdRight, d0, d1, holdAngle, hU0, hV0, hU1, hV1, sf, ef);
					}
					k++;
				}
			}
		}

		if (stretched || dBodyEnd < visLimit)
		{
			if (dStart < dBodyEnd)
				meshPushQuad(dirX, dirY, perpX, perpY, endLeft, endRight, dBodyEnd, dTip, endAngle, eU0, eV0, eU1, eV1, 0, 1);
			else
			{
				var clipRatio:Float = (endCapLen > 0) ? FlxMath.bound((dStart - dBodyEnd) / endCapLen, 0, 1) : 0;
				meshPushQuad(dirX, dirY, perpX, perpY, endLeft, endRight, dStart, dTip, endAngle, eU0, eV0, eU1, eV1, clipRatio, 1);
			}
		}

		if (_meshQuads <= 0)
			return;

		_meshIdx.length = _meshQuads * 6;

		var centerX:Float = (copyX ? (lastStrum.x + offsetX) : x) + (width * 0.5);
		var centerY:Float = lastStrum.y + offsetY + correctionOffset + getStrumHalfSize();

		for (camera in cameras)
		{
			if (!camera.visible || !camera.exists)
				continue;

			_point.set(centerX - camera.scroll.x * scrollFactor.x, centerY - camera.scroll.y * scrollFactor.y);
			camera.drawTriangles(drawGraphic, _meshVerts, _meshIdx, _meshUVs, null, _point, blend, false, antialiasing, colorTransform, drawShader);
		}
	}

	@:noCompletion
	override function set_clipRect(rect:FlxRect):FlxRect
	{
		clipRect = rect;

		if (frames != null)
			frame = frames.frames[animation.frameIndex];

		return rect;
	}
}