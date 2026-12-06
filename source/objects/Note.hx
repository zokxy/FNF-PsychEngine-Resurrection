package objects;

import backend.animation.PsychAnimationController;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

import objects.StrumNote;

import flixel.math.FlxRect;
import flixel.graphics.frames.FlxFrame;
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

	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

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

	public var tail:Array<Note> = [];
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

	public var noteSplashData:NoteSplashData = {
		disabled: false,
		texture: null,
		antialiasing: !PlayState.isPixelStage,
		useGlobalShader: false,
		useRGBShader: (PlayState.SONG != null) ? !(PlayState.SONG.disableNoteRGB == true) : true,
		r: -1,
		g: -1,
		b: -1,
		a: ClientPrefs.data.splashAlpha
	};

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var offsetAngle:Float = 0;
	public var multAlpha:Float = 1;
	public var multSpeed(default, set):Float = 1;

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
	function get_hitsoundVolume():Float {
		if(ClientPrefs.data.hitsoundVolume > 0)
			return ClientPrefs.data.hitsoundVolume;
		return hitsoundForce ? hitsoundVolume : 0.0;
	}
	public var hitsound:String = 'hitsound';

	public var lastStrum:StrumNote;
	public var lastSongSpeed:Float = 1;

	static var _sustainVertsFull:Vector<Float>;
	static var _sustainUVsFull:Vector<Float>;
	static var _sustainIndicesFull:Vector<Int>;
	static var _sustainVertsSingle:Vector<Float>;
	static var _sustainUVsSingle:Vector<Float>;
	static var _sustainIndicesSingle:Vector<Int>;

	inline function useVSliceSustain():Bool
	{
		return PlayState.SONG != null && PlayState.SONG.vsliceSustains == true;
	}

	private function set_multSpeed(value:Float):Float {
		resizeByRatio(value / multSpeed);
		multSpeed = value;
		return value;
	}

	public function resizeByRatio(ratio:Float)
	{
		if(isSustainNote && animation.curAnim != null && !animation.curAnim.name.endsWith('end'))
		{
			scale.y *= ratio;
			updateHitbox();
		}
	}

	private function set_texture(value:String):String {
		if(texture != value) reloadNote(value);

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

	private function set_noteType(value:String):String {
		noteSplashData.texture = PlayState.SONG != null ? PlayState.SONG.splashSkin : 'noteSplashes/noteSplashes';
		defaultRGB();

		if(noteData > -1 && noteType != value) {
			switch(value) {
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
		if(createdFrom == null) createdFrom = PlayState.instance;

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		this.inEditor = inEditor;
		this.moves = false;

		x += (ClientPrefs.data.middleScroll ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X) + 50;
		y -= 2000;
		this.strumTime = strumTime;
		if(!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		this.noteData = noteData;

		if(noteData > -1)
		{
			rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			if(PlayState.SONG != null && PlayState.SONG.disableNoteRGB) rgbShader.enabled = false;
			texture = '';

			x += swagWidth * (noteData);
			if(!isSustainNote && noteData < colArray.length) {
				var animToPlay:String = colArray[noteData % colArray.length];
				animation.play(animToPlay + 'Scroll');
			}
		}

		if(prevNote != null)
			prevNote.nextNote = this;

		if (isSustainNote && prevNote != null)
		{
			alpha = 0.6;
			multAlpha = 0.6;
			hitsoundDisabled = true;
			if(ClientPrefs.data.downScroll) flipY = true;

			offsetX += width / 2;
			copyAngle = false;

			animation.play(colArray[noteData % colArray.length] + 'holdend');

			updateHitbox();

			offsetX -= width / 2;

			if (PlayState.isPixelStage)
				offsetX += 30;

			if (prevNote.isSustainNote)
			{
				prevNote.animation.play(colArray[prevNote.noteData % colArray.length] + 'hold');

				prevNote.scale.y *= Conductor.stepCrochet / 100 * 1.05;
				if(createdFrom != null && createdFrom.songSpeed != null) prevNote.scale.y *= createdFrom.songSpeed;

				if(PlayState.isPixelStage) {
					prevNote.scale.y *= 1.19;
					prevNote.scale.y *= (6 / height);
				}
				prevNote.updateHitbox();
			}

			if(PlayState.isPixelStage)
			{
				scale.y *= PlayState.daPixelZoom;
				updateHitbox();
			}
			earlyHitMult = 0;
		}
		else if(!isSustainNote)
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

	var _lastNoteOffX:Float = 0;
	static var _lastValidChecked:String;
	public var originalHeight:Float = 6;
	public var correctionOffset:Float = 0;
	public function reloadNote(texture:String = '', postfix:String = '') {
		if(texture == null) texture = '';
		if(postfix == null) postfix = '';

		var skin:String = texture + postfix;
		if(texture.length < 1)
		{
			skin = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
			if(skin == null || skin.length < 1)
				skin = defaultNoteSkin + postfix;
		}
		else rgbShader.enabled = false;

		var animName:String = null;
		if(animation.curAnim != null) {
			animName = animation.curAnim.name;
		}

		var skinPixel:String = skin;
		var lastScaleY:Float = scale.y;
		var skinPostfix:String = getNoteSkinPostfix();
		var customSkin:String = skin + skinPostfix;
		var path:String = PlayState.isPixelStage ? 'pixelUI/' : '';
		if(customSkin == _lastValidChecked || Paths.fileExists('images/' + path + customSkin + '.png', IMAGE))
		{
			skin = customSkin;
			_lastValidChecked = customSkin;
		}
		else skinPostfix = '';

		if(PlayState.isPixelStage) {
			if(isSustainNote) {
				var graphic = Paths.image('pixelUI/' + skinPixel + 'ENDS' + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 2));
				originalHeight = graphic.height / 2;
			} else {
				var graphic = Paths.image('pixelUI/' + skinPixel + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 5));
			}
			setGraphicSize(Std.int(width * PlayState.daPixelZoom));
			loadPixelNoteAnims();
			antialiasing = false;

			if(isSustainNote) {
				offsetX += _lastNoteOffX;
				_lastNoteOffX = (width - 7) * (PlayState.daPixelZoom / 2);
				offsetX -= _lastNoteOffX;
			}
		} else {
			frames = Paths.getSparrowAtlas(skin);
			loadNoteAnims();
			if(!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}

		if(isSustainNote) {
			scale.y = lastScaleY;
		}
		updateHitbox();

		if(animName != null)
			animation.play(animName, true);
	}

	public static function getNoteSkinPostfix()
	{
		var skin:String = '';
		if(ClientPrefs.data.noteSkin != ClientPrefs.defaultData.noteSkin)
			skin = '-' + ClientPrefs.data.noteSkin.trim().toLowerCase().replace(' ', '_');
		return skin;
	}

	function loadNoteAnims() {
		if (colArray[noteData] == null)
			return;

		if (isSustainNote)
		{
			if (noteData == 0) attemptToAddAnimationByPrefix('purpleholdend', 'pruple end hold', 24, true);
			animation.addByPrefix(colArray[noteData] + 'holdend', colArray[noteData] + ' hold end', 24, true);
			animation.addByPrefix(colArray[noteData] + 'hold', colArray[noteData] + ' hold piece', 24, true);
		}
		else animation.addByPrefix(colArray[noteData] + 'Scroll', colArray[noteData] + '0');

		setGraphicSize(Std.int(width * 0.7));
		updateHitbox();
	}

	function loadPixelNoteAnims() {
		if (colArray[noteData] == null)
			return;

		if(isSustainNote)
		{
			animation.add(colArray[noteData] + 'holdend', [noteData + 4], 24, true);
			animation.add(colArray[noteData] + 'hold', [noteData], 24, true);
		} else animation.add(colArray[noteData] + 'Scroll', [noteData + 4], 24, true);
	}

	function attemptToAddAnimationByPrefix(name:String, prefix:String, framerate:Float = 24, doLoop:Bool = true)
	{
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, prefix);
		if(animFrames.length < 1) return;

		animation.addByPrefix(name, prefix, framerate, doLoop);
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
				if(!isSustainNote || (prevNote != null && prevNote.wasGoodHit && !ignoreNote))
					wasGoodHit = true;
			}
		}

		if (tooLate && !inEditor)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}

	override public function destroy()
	{
		if (prevNote != null && prevNote != this && prevNote.nextNote == this)
			prevNote.nextNote = null;
		if (nextNote != null && nextNote != this && nextNote.prevNote == this && !nextNote.isSustainNote)
			nextNote.prevNote = null;
		prevNote = null;
		nextNote = null;
		parent = null;
		if (isSustainNote) tail = null;
		rgbShader = null;
		lastStrum = null;
		super.destroy();
	}

	public function followStrumNote(myStrum:StrumNote, fakeCrochet:Float, songSpeed:Float = 1)
	{
		lastStrum = myStrum;
		lastSongSpeed = songSpeed;

		var strumX:Float = myStrum.x;
		var strumY:Float = myStrum.y;
		var strumAngle:Float = myStrum.angle;
		var strumAlpha:Float = myStrum.alpha;
		var strumDirection:Float = myStrum.direction;

		distance = (0.45 * (Conductor.songPosition - strumTime) * songSpeed * multSpeed);
		if (!myStrum.downScroll) distance *= -1;

		if (copyAngle)
			angle = strumDirection - 90 + strumAngle + offsetAngle;

		if (copyAlpha)
			alpha = strumAlpha * multAlpha;

		if (copyX)
			x = strumX + offsetX + myStrum.directionCos * distance;

		if (copyY)
		{
			y = strumY + offsetY + correctionOffset + myStrum.directionSin * distance;
			if (myStrum.downScroll && isSustainNote)
			{
				if (PlayState.isPixelStage)
					y -= PlayState.daPixelZoom * 9.5 * lineScale;

				y -= (frameHeight * scale.y) - (Note.swagWidth * lineScale / 2);
			}
		}
	}

	public function clipToStrumNote(myStrum:StrumNote)
	{
		if (useVSliceSustain() && isSustainNote && !inEditor && parent != null && parent.tail != null && parent.tail.length > 0)
			return;

		var center:Float = myStrum.y + offsetY + (Note.swagWidth * lineScale) / 2;
		if((mustPress || !ignoreNote) && (wasGoodHit || (prevNote != null && prevNote.wasGoodHit && !canBeHit)))
		{
			var swagRect:FlxRect = clipRect;
			FlxRect.get(0, 0, frameWidth, frameHeight);

			if (myStrum.downScroll)
			{
				if(y - offset.y * scale.y + height >= center)
				{
					swagRect.width = frameWidth;
					swagRect.height = (center - y) / scale.y;
					swagRect.y = frameHeight - swagRect.height;
				}
			}
			else if (y + offset.y * scale.y <= center)
			{
				swagRect.y = (center - y) / scale.y;
				swagRect.width = width / scale.x;
				swagRect.height = (height / scale.y) - swagRect.y;
			}
			clipRect = swagRect;
		}
	}

	static function ensureSustainBuffers():Void
	{
		if (_sustainIndicesFull != null)
			return;

		_sustainVertsFull = new Vector<Float>(16, true);
		_sustainUVsFull = new Vector<Float>(16, true);
		_sustainIndicesFull = new Vector<Int>(12, true);
		_sustainIndicesFull[0] = 0;  _sustainIndicesFull[1] = 1;  _sustainIndicesFull[2] = 2;
		_sustainIndicesFull[3] = 1;  _sustainIndicesFull[4] = 3;  _sustainIndicesFull[5] = 2;
		_sustainIndicesFull[6] = 4;  _sustainIndicesFull[7] = 5;  _sustainIndicesFull[8] = 6;
		_sustainIndicesFull[9] = 5;  _sustainIndicesFull[10] = 7; _sustainIndicesFull[11] = 6;

		_sustainVertsSingle = new Vector<Float>(8, true);
		_sustainUVsSingle = new Vector<Float>(8, true);
		_sustainIndicesSingle = new Vector<Int>(6, true);
		_sustainIndicesSingle[0] = 0; _sustainIndicesSingle[1] = 1; _sustainIndicesSingle[2] = 2;
		_sustainIndicesSingle[3] = 1; _sustainIndicesSingle[4] = 3; _sustainIndicesSingle[5] = 2;
	}

	function isSustainMeshLeader():Bool
	{
		var tail:Array<Note> = parent.tail;
		var lastIdx:Int = tail.length - 1;
		for (i in 0...tail.length)
		{
			var n:Note = tail[i];
			if (n == null || !n.exists || !n.alive || !n.spawned)
				continue;

			if (i < lastIdx && n.wasGoodHit && Conductor.songPosition >= tail[i + 1].strumTime)
				continue;

			return n == this;
		}
		return false;
	}

	override public function draw():Void
	{
		if (!useVSliceSustain() || !isSustainNote || inEditor || parent == null || parent.tail == null || parent.tail.length == 0)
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
		var col:String = colArray[noteData % colArray.length];
		var holdAnim = animation.getByName(col + 'hold');
		var endAnim = animation.getByName(col + 'holdend');
		if (holdAnim == null || endAnim == null)
		{
			super.draw();
			return;
		}

		@:privateAccess var holdFrames:Array<Int> = holdAnim.frames;
		@:privateAccess var endFrames:Array<Int> = endAnim.frames;
		if (holdFrames == null || endFrames == null || holdFrames.length == 0 || endFrames.length == 0)
		{
			super.draw();
			return;
		}

		var holdIdx:Int = (holdFrames.length > 1)
			? holdFrames[Std.int(Math.max(0, Conductor.songPosition) * 0.001 * holdAnim.frameRate) % holdFrames.length]
			: holdFrames[0];
		var endIdx:Int = (endFrames.length > 1)
			? endFrames[Std.int(Math.max(0, Conductor.songPosition) * 0.001 * endAnim.frameRate) % endFrames.length]
			: endFrames[0];

		var holdFrame:FlxFrame = frames.frames[holdIdx];
		var endFrame:FlxFrame = frames.frames[endIdx];
		if (holdFrame == null || endFrame == null)
			return;

		var tail:Array<Note> = parent.tail;
		var lastSeg:Note = tail[tail.length - 1];

		var pxPerMs:Float = 0.45 * lastSongSpeed * multSpeed;
		var scaleX:Float = Math.abs(scale.x);
		var halfW:Float = (holdFrame.frame.width * scaleX) * 0.5;
		var endCapLen:Float = endFrame.frame.height * scaleX;

		var shouldClip:Bool = (mustPress || !ignoreNote) && (wasGoodHit || (prevNote != null && prevNote.wasGoodHit && !canBeHit && !tooLate && !missed));
		var dStart:Float = shouldClip
			? Math.max(0, (parent.strumTime - Conductor.songPosition) * pxPerMs)
			: (strumTime - Conductor.songPosition) * pxPerMs;
		var dBodyEnd:Float = (lastSeg.strumTime - Conductor.songPosition) * pxPerMs;
		var dTip:Float = dBodyEnd + endCapLen;

		if (dStart >= dTip)
			return;

		ensureSustainBuffers();

		var scrollSign:Float = lastStrum.downScroll ? -1.0 : 1.0;
		var dirX:Float = lastStrum.directionCos * scrollSign;
		var dirY:Float = lastStrum.directionSin * scrollSign;
		var perpX:Float = lastStrum.directionSin;
		var perpY:Float = -lastStrum.directionCos;

		var holdInsetV:Float = (!PlayState.isPixelStage && graphic.height > 0 && holdFrame.frame.height > 4) ? (1.5 / graphic.height) : 0.0;
		var endInsetV:Float = (!PlayState.isPixelStage && graphic.height > 0 && endFrame.frame.height > 4) ? (1.5 / graphic.height) : 0.0;

		var hU0:Float = holdFrame.uv.x;
		var hV0:Float = holdFrame.uv.y + holdInsetV;
		var hU1:Float = holdFrame.uv.width;
		var hV1:Float = holdFrame.uv.height - holdInsetV;

		var eU0:Float = endFrame.uv.x;
		var eV0:Float = endFrame.uv.y + endInsetV;
		var eU1:Float = endFrame.uv.width;
		var eV1:Float = endFrame.uv.height;

		var verts:Vector<Float>;
		var uvs:Vector<Float>;
		var indices:Vector<Int>;

		if (dStart < dBodyEnd)
		{
			verts = _sustainVertsFull;
			uvs = _sustainUVsFull;
			indices = _sustainIndicesFull;

			var sLX:Float = dirX * dStart - perpX * halfW;
			var sLY:Float = dirY * dStart - perpY * halfW;
			var sRX:Float = dirX * dStart + perpX * halfW;
			var sRY:Float = dirY * dStart + perpY * halfW;

			var mLX:Float = dirX * dBodyEnd - perpX * halfW;
			var mLY:Float = dirY * dBodyEnd - perpY * halfW;
			var mRX:Float = dirX * dBodyEnd + perpX * halfW;
			var mRY:Float = dirY * dBodyEnd + perpY * halfW;

			var tLX:Float = dirX * dTip - perpX * halfW;
			var tLY:Float = dirY * dTip - perpY * halfW;
			var tRX:Float = dirX * dTip + perpX * halfW;
			var tRY:Float = dirY * dTip + perpY * halfW;

			verts[0] = sLX;  verts[1] = sLY;
			verts[2] = sRX;  verts[3] = sRY;
			verts[4] = mLX;  verts[5] = mLY;
			verts[6] = mRX;  verts[7] = mRY;

			verts[8] = mLX;  verts[9] = mLY;
			verts[10] = mRX; verts[11] = mRY;
			verts[12] = tLX; verts[13] = tLY;
			verts[14] = tRX; verts[15] = tRY;

			uvs[0] = hU0;  uvs[1] = hV0;
			uvs[2] = hU1;  uvs[3] = hV0;
			uvs[4] = hU0;  uvs[5] = hV1;
			uvs[6] = hU1;  uvs[7] = hV1;

			uvs[8] = eU0;  uvs[9] = eV0;
			uvs[10] = eU1; uvs[11] = eV0;
			uvs[12] = eU0; uvs[13] = eV1;
			uvs[14] = eU1; uvs[15] = eV1;
		}
		else
		{
			verts = _sustainVertsSingle;
			uvs = _sustainUVsSingle;
			indices = _sustainIndicesSingle;

			var clipRatio:Float = (endCapLen > 0) ? (dStart - dBodyEnd) / endCapLen : 0;
			var clippedEV0:Float = eV0 + (eV1 - eV0) * clipRatio;

			verts[0] = dirX * dStart - perpX * halfW;
			verts[1] = dirY * dStart - perpY * halfW;
			verts[2] = dirX * dStart + perpX * halfW;
			verts[3] = dirY * dStart + perpY * halfW;

			verts[4] = dirX * dTip - perpX * halfW;
			verts[5] = dirY * dTip - perpY * halfW;
			verts[6] = dirX * dTip + perpX * halfW;
			verts[7] = dirY * dTip + perpY * halfW;

			uvs[0] = eU0; uvs[1] = clippedEV0;
			uvs[2] = eU1; uvs[3] = clippedEV0;
			uvs[4] = eU0; uvs[5] = eV1;
			uvs[6] = eU1; uvs[7] = eV1;
		}

		var centerX:Float = (copyX ? (lastStrum.x + offsetX) : x) + (width * 0.5);
		var centerY:Float = lastStrum.y + offsetY + (Note.swagWidth * lineScale * 0.5);

		for (camera in cameras)
		{
			if (!camera.visible || !camera.exists)
				continue;

			_point.set(centerX - camera.scroll.x * scrollFactor.x, centerY - camera.scroll.y * scrollFactor.y);
			camera.drawTriangles(graphic, verts, indices, uvs, null, _point, blend, false, antialiasing, colorTransform, shader);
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