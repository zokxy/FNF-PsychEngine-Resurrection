package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import states.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;
	@:optional var stable_flip:Bool;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

class Character extends FlxSprite
{
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4;
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false;
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;
	public var stableFlip:Bool = false;

	var _lastPlayedAnimation:String = '';
	var _curLoopAnim:String = null;
	var _loopAnimMap:Map<String, String> = new Map();
	var _curIsSing:Bool = false;
	var _curIsMiss:Bool = false;
	var _curIsHey:Bool = false;
	var _isGf:Bool=false;
	var _animNoteIdx:Int=0;
	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		animation = new PsychAnimationController(this);
		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);

		switch (curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	public function changeCharacter(character:String)
	{
		animation.destroyAnimations();
		_lastPlayedAnimation='';
		_curLoopAnim=null;
		_curIsSing=_curIsMiss=_curIsHey=false;
		_animNoteIdx=0;
		animationsArray = [];
		animOffsets.clear();
		_loopAnimMap.clear();
		missingCharacter = false;
		missingText = FlxDestroyUtil.destroy(missingText);

		curCharacter = character;
		_isGf = (curCharacter == 'gf' || curCharacter.startsWith('gf-'));
		var characterPath:String = 'characters/$character.json';

		var path:String = Paths.getPath(characterPath, TEXT);
		#if MODS_ALLOWED
		if (!FileSystem.exists(path))
		#else
		if (!Assets.exists(path))
		#end
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json');
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n$character.json', 16);
			missingText.alignment = CENTER;
			missingText.active = false;
		}

		try
		{
			#if MODS_ALLOWED
			loadCharacterFile(Json.parse(File.getContent(path)));
			#else
			loadCharacterFile(Json.parse(Assets.getText(path)));
			#end
		}
		catch (e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}

		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		recalculateDanceIdle();
		dance();
	}

	public function loadCharacterFile(json:Dynamic)
	{
		isAnimateAtlas = false;

		#if flxanimate
		atlas = FlxDestroyUtil.destroy(atlas);
		var animToFind:String = Paths.getPath('images/' + json.image + '/Animation.json', TEXT);
		if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			isAnimateAtlas = true;
		#end

		scale.set(1, 1);
		updateHitbox();

		if (!isAnimateAtlas)
		{
			var splitImages:Array<String> = [for (part in (cast json.image : String).split(',')) part.trim()];
			frames = Paths.getMultiAtlas(splitImages);
		}
		#if flxanimate
		else
		{
			stableFlip = (json.stable_flip == true);
			atlas = new FlxAnimate();
			atlas.stableFlip = stableFlip;
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, json.image);
			}
			catch (e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${json.image}: $e');
			}
		}
		#end

		imageFile = json.image;
		jsonScale = (json.scale != null && json.scale > 0) ? json.scale : 1;
		if (jsonScale != 1)
		{
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		positionArray = (json.position != null && json.position.length >= 2) ? json.position : [0, 0];
		cameraPosition = (json.camera_position != null && json.camera_position.length >= 2) ? json.camera_position : [0, 0];

		healthIcon = json.healthicon != null ? json.healthicon : 'face';
		singDuration = json.sing_duration != null ? json.sing_duration : 4;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		animationsArray = json.animations;
		if (animationsArray != null && animationsArray.length > 0)
		{
			for (anim in animationsArray)
			{
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop;
				var animIndices:Array<Int> = anim.indices;

				if (!isAnimateAtlas)
				{
					if (animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop);
				}
				#if flxanimate
				else
				{
					if (animIndices != null && animIndices.length > 0)
						atlas.anim.addBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
					else
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
				}
				#end

				if (anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if (isAnimateAtlas) copyAtlasValues();
		#end
	}

	override function update(elapsed:Float)
	{
		#if flxanimate
		if (isAnimateAtlas && atlas != null) atlas.update(elapsed);
		#end

		if (debugMode || isAnimationNull())
		{
			super.update(elapsed);
			return;
		}

		if (!isAnimateAtlas && animation.curAnim != null && animation.curAnim.name != _lastPlayedAnimation)
		{
			_lastPlayedAnimation = animation.curAnim.name;
			_curIsSing = _lastPlayedAnimation.startsWith('sing');
			_curIsMiss = _lastPlayedAnimation.endsWith('miss');
			_curIsHey = (_lastPlayedAnimation == 'hey' || _lastPlayedAnimation == 'cheer');
			_curLoopAnim = _loopAnimMap.get(_lastPlayedAnimation);
		}

		var finished:Bool = isAnimationFinished();

		if (heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if (heyTimer <= 0)
			{
				if (specialAnim && _curIsHey)
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if (specialAnim && finished)
		{
			specialAnim = false;
			dance();
		}
		else if (_curIsMiss && finished)
		{
			dance();
			finishAnimation();
		}

		if(curCharacter=='pico-speaker')
		{
			if(_animNoteIdx<animationNotes.length && Conductor.songPosition>animationNotes[_animNoteIdx][0])
			{
				var noteData:Int=(animationNotes[_animNoteIdx][1]>2 ? 3 : 1)+FlxG.random.int(0,1);
				playAnim('shoot'+noteData,true);
				_animNoteIdx++;
			}
			if(isAnimationFinished() && !isAnimateAtlas && animation.curAnim!=null)
				playAnim(_lastPlayedAnimation,false,false,Std.int(Math.max(0,animation.curAnim.frames.length-3)));
		}

		if (_curIsSing) holdTimer += elapsed;
		else if (isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer > 0 && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null && FlxG.sound.music.pitch != 0 ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		if (_curLoopAnim != null && isAnimationFinished())
			playAnim(_curLoopAnim);

		super.update(elapsed);
	}

	inline public function isAnimationNull():Bool
	{
		#if flxanimate
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas == null || atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
		#else
		return animation.curAnim == null;
		#end
	}

	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	public function isAnimationFinished():Bool
	{
		if (isAnimationNull()) return false;
		#if flxanimate
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
		#else
		return animation.curAnim.finished;
		#end
	}

	public function finishAnimation():Void
	{
		if (isAnimationNull()) return;
		#if flxanimate
		if (!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
		#else
		animation.curAnim.finish();
		#end
	}

	inline public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if (isAnimationNull()) return false;
		#if flxanimate
		return !isAnimateAtlas ? animation.curAnim.paused : !atlas.anim.isPlaying;
		#else
		return animation.curAnim.paused;
		#end
	}
	private function set_animPaused(value:Bool):Bool
	{
		if (isAnimationNull()) return value;
		#if flxanimate
		if (!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if (value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}
		#else
		animation.curAnim.paused = value;
		#end
		return value;
	}

	public var danced:Bool = false;

	public function dance()
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			if (danceIdle)
			{
				danced = !danced;
				playAnim((danced ? 'danceRight' : 'danceLeft') + idleSuffix);
			}
			else if (hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix);
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		specialAnim = false;
		#if flxanimate
		if (!isAnimateAtlas)
			animation.play(AnimName, Force, Reversed, Frame);
		else if (atlas != null)
		{
			atlas.anim.play(AnimName, Force, Reversed, Frame);
			atlas.update(0);
		}
		#else
		animation.play(AnimName, Force, Reversed, Frame);
		#end

		_lastPlayedAnimation = (!isAnimateAtlas && animation.curAnim != null)
			? animation.curAnim.name
			: (AnimName != null ? AnimName : '');
		_curIsSing = _lastPlayedAnimation.startsWith('sing');
		_curIsMiss = _lastPlayedAnimation.endsWith('miss');
		_curIsHey = (_lastPlayedAnimation == 'hey' || _lastPlayedAnimation == 'cheer');
		_curLoopAnim = _loopAnimMap.get(_lastPlayedAnimation);
		var daOffset = animOffsets.get(_lastPlayedAnimation);
		if (daOffset != null)
			offset.set(daOffset[0], daOffset[1]);

		if (_isGf)
		{
			if (AnimName == 'singLEFT') danced = true;
			else if (AnimName == 'singRIGHT') danced = false;
			else if (AnimName == 'singUP' || AnimName == 'singDOWN') danced = !danced;
		}
	}

	function loadMappedAnims():Void
	{
		_animNoteIdx=0;
		animationNotes=[];
		try
		{
			var songData:SwagSong = Song.getChart('picospeaker', Paths.formatToSongPath(Song.loadedSongName));
			if (songData != null)
				for (section in songData.notes)
					for (songNotes in section.sectionNotes)
						animationNotes.push(songNotes);

			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch (e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle()
	{
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		if (settingCharacterUp)
			danceEveryNumBeats = danceIdle ? 1 : 2;
		else if (lastDanceIdle != danceIdle)
			danceEveryNumBeats = Math.round(Math.max(danceIdle ? danceEveryNumBeats / 2 : danceEveryNumBeats * 2, 1));

		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
		if (name != null && name.length > 5 && name.endsWith('-loop'))
			_loopAnimMap.set(name.substr(0, name.length - 5), name);
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	@:allow(states.editors.CharacterEditorState)
	public var isAnimateAtlas(default, null):Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;
	#end

	inline function drawMissingOverlay():Void
	{
		if (missingCharacter && visible && missingText != null)
		{
			missingText.x = x + width * 0.5 - 150;
			missingText.y = y + height * 0.5 - 10;
			missingText.draw();
		}
	}

	public override function draw()
	{
		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if (missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		#if flxanimate
		if (isAnimateAtlas)
		{
			if (atlas != null && atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				atlas.draw();
				alpha = lastAlpha;
				color = lastColor;
				drawMissingOverlay();
			}
			else if (missingCharacter)
			{
				alpha = lastAlpha;
				color = lastColor;
			}
			return;
		}
		#end

		super.draw();
		if (missingCharacter)
		{
			alpha = lastAlpha;
			color = lastColor;
			drawMissingOverlay();
		}
	}

	#if flxanimate
	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor.copyFrom(scrollFactor);
			atlas.scale.copyFrom(scale);
			atlas.offset.copyFrom(offset);
			atlas.origin.copyFrom(origin);
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}
	#end

	public override function destroy()
	{
		#if flxanimate
		atlas = FlxDestroyUtil.destroy(atlas);
		#end
		missingText = FlxDestroyUtil.destroy(missingText);
		extraData.clear();
		animOffsets.clear();
		_loopAnimMap.clear();
		super.destroy();
	}
}