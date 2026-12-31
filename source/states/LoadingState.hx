package states;

import lime.app.Future;
import sys.thread.FixedThreadPool;
import haxe.Json;
import lime.utils.Assets;
import openfl.display.BitmapData;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import flixel.graphics.FlxGraphic;
import flixel.FlxState;

import flash.media.Sound;

import backend.Song;
import backend.StageData;
import objects.Character;

import sys.thread.Mutex;

import objects.Note;
import objects.NoteSplash;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

#if cpp
@:headerCode('
#include <iostream>
#include <thread>
')
#end
class LoadingState extends MusicBeatState
{
	public static var loaded:Int = 0;
	public static var loadMax:Int = 0;
	public static var preloadedAssets:Array<String> = [];

	static var requestedBitmaps:Map<String, BitmapData> = [];
	static var requestedSounds:Map<String, Sound> = [];
	static var reusedAssets:Array<String> = [];

	static var _loadGeneration:Int = 0;
	static var _dirPrepared:Bool = false;

	static var mutex:Mutex = new Mutex();
	static var threadPool:FixedThreadPool = null;

	public static function keepPreloaded():Void
	{
		for (key in preloadedAssets)
			if (key != null) Paths.trackAsset(key);
		preloadedAssets.resize(0);
	}

	function new(target:FlxState, stopMusic:Bool)
	{
		this.target = target;
		this.stopMusic = stopMusic;

		super();
	}

	inline static public function loadAndSwitchState(target:FlxState, stopMusic = false, intrusive:Bool = true)
		MusicBeatState.switchState(getNextState(target, stopMusic, intrusive));

	var target:FlxState = null;
	var stopMusic:Bool = false;
	var dontUpdate:Bool = false;

	var barGroup:FlxSpriteGroup;
	var bar:FlxSprite;
	var barWidth:Int = 0;
	var intendedPercent:Float = 0;
	var curPercent:Float = 0;
	var stateChangeDelay:Float = 0;

	#if PSYCH_WATERMARKS
	var logo:FlxSprite;
	var pessy:FlxSprite;
	var loadingText:FlxText;
	var _lastDotStep:Int = -1;

	var timePassed:Float = 0;
	var shakeFl:Float = 0;
	var shakeMult:Float = 0;

	var isSpinning:Bool = false;
	var spawnedPessy:Bool = false;
	var pressedTimes:Int = 0;
	var _pessyTimer:FlxTimer = null;
	#else
	var funkay:FlxSprite;
	#end

	#if HSCRIPT_ALLOWED
	var hscript:HScript;
	#end

	override function create()
	{
		persistentUpdate = true;
		barGroup = new FlxSpriteGroup();
		add(barGroup);

		var barBack:FlxSprite = new FlxSprite(0, 660).makeGraphic(1, 1, FlxColor.BLACK);
		barBack.scale.set(FlxG.width - 300, 25);
		barBack.updateHitbox();
		barBack.screenCenter(X);
		barGroup.add(barBack);

		bar = new FlxSprite(barBack.x + 5, barBack.y + 5).makeGraphic(1, 1, FlxColor.WHITE);
		bar.scale.set(0, 15);
		bar.updateHitbox();
		barGroup.add(bar);
		barWidth = Std.int(barBack.width - 10);

		#if HSCRIPT_ALLOWED
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.trim().length > 0)
		{
			var scriptPath:String = 'mods/${Mods.currentModDirectory}/data/LoadingScreen.hx';
			if (FileSystem.exists(scriptPath))
			{
				try
				{
					hscript = new HScript(null, scriptPath);
					hscript.set('getLoaded', function() return loaded);
					hscript.set('getLoadMax', function() return loadMax);
					hscript.set('barBack', barBack);
					hscript.set('bar', bar);

					if (hscript.exists('onCreate'))
					{
						hscript.call('onCreate');
						return super.create();
					}
				}
				catch (e:IrisError)
				{
					var pos:HScriptInfos = cast {fileName: scriptPath, showLine: false};
					Iris.error(Printer.errorToString(e, false), pos);
				}
				if (hscript != null) hscript.destroy();
				hscript = null;
			}
		}
		#end

		#if PSYCH_WATERMARKS
		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.setGraphicSize(Std.int(FlxG.width));
		bg.color = 0xFFD16FFF;
		bg.updateHitbox();
		addBehindBar(bg);

		loadingText = new FlxText(520, 600, 400, Language.getPhrase('now_loading', 'Now Loading', ['...']), 32);
		loadingText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		loadingText.borderSize = 2;
		addBehindBar(loadingText);

		logo = new FlxSprite(0, 0).loadGraphic(Paths.image('loading_screen/icon'));
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.scale.set(0.75, 0.75);
		logo.updateHitbox();
		logo.screenCenter();
		logo.x -= 50;
		logo.y -= 40;
		addBehindBar(logo);
		#else
		var bg = new FlxSprite().makeGraphic(1, 1, 0xFFCAFF4D);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.screenCenter();
		addBehindBar(bg);

		funkay = new FlxSprite(0, 0).loadGraphic(Paths.image('funkay'));
		funkay.antialiasing = ClientPrefs.data.antialiasing;
		funkay.setGraphicSize(0, FlxG.height);
		funkay.updateHitbox();
		addBehindBar(funkay);
		#end
		super.create();

		if (stateChangeDelay <= 0 && checkLoaded(3))
		{
			dontUpdate = true;
			onLoad();
		}
	}

	function addBehindBar(obj:flixel.FlxBasic)
	{
		insert(members.indexOf(barGroup), obj);
	}

	var transitioning:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (dontUpdate) return;

		if (!transitioning)
		{
			if (!finishedLoading && checkLoaded(3))
			{
				if (stateChangeDelay <= 0)
				{
					transitioning = true;
					onLoad();
					return;
				}
				else stateChangeDelay = Math.max(0, stateChangeDelay - elapsed);
			}
			intendedPercent = (loadMax > 0) ? (loaded / loadMax) : 1;
		}

		if (curPercent != intendedPercent)
		{
			if (Math.abs(curPercent - intendedPercent) < 0.001) curPercent = intendedPercent;
			else curPercent = FlxMath.lerp(intendedPercent, curPercent, Math.exp(-elapsed * 15));

			bar.scale.x = barWidth * curPercent;
			bar.updateHitbox();
		}

		#if HSCRIPT_ALLOWED
		if (hscript != null)
		{
			if (hscript.exists('onUpdate')) hscript.call('onUpdate', [elapsed]);
			return;
		}
		#end

		#if PSYCH_WATERMARKS
		timePassed += elapsed;
		shakeFl += elapsed * 3000;
		var dotStep:Int = Math.floor(timePassed % 1 * 3);
		if (dotStep != _lastDotStep)
		{
			_lastDotStep = dotStep;
			var dots:String = switch (dotStep)
			{
				case 0: '.';
				case 1: '..';
				default: '...';
			}
			loadingText.text = Language.getPhrase('now_loading', 'Now Loading{1}', [dots]);
		}

		if (!spawnedPessy)
		{
			if (!transitioning && controls.ACCEPT)
			{
				shakeMult = 1;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				pressedTimes++;
			}
			shakeMult = Math.max(0, shakeMult - elapsed * 5);
			logo.offset.x = Math.sin(shakeFl * Math.PI / 180) * shakeMult * 100;

			if (pressedTimes >= 5)
			{
				FlxG.camera.fade(0xAAFFFFFF, 0.5, true);
				logo.visible = false;
				spawnedPessy = true;
				stateChangeDelay = 5;
				FlxG.sound.play(Paths.sound('secret'));

				pessy = new FlxSprite(700, 140);
				pessy.frames = Paths.getSparrowAtlas('loading_screen/pessy');
				pessy.animation.addByPrefix('run', 'run', 24, true);
				pessy.animation.addByPrefix('spin', 'spin', 24, true);
				pessy.antialiasing = ClientPrefs.data.antialiasing;
				pessy.flipX = (logo.offset.x > 0);
				pessy.visible = false;

				_pessyTimer = new FlxTimer().start(0.01, function(tmr:FlxTimer) {
					pessy.x = FlxG.width + 200;
					pessy.velocity.x = -1100;
					if (pessy.flipX)
					{
						pessy.x = -pessy.width - 200;
						pessy.velocity.x *= -1;
					}

					pessy.visible = true;
					pessy.animation.play('run', true);
					#if ACHIEVEMENTS_ALLOWED Achievements.unlock('pessy_easter_egg'); #end

					insert(members.indexOf(loadingText), pessy);
				});
			}
		}
		else if (!isSpinning && ((pessy.flipX && pessy.x > FlxG.width) || (!pessy.flipX && pessy.x < -pessy.width)))
		{
			isSpinning = true;
			pessy.animation.play('spin', true);
			pessy.flipX = false;
			pessy.x = 500;
			pessy.y = FlxG.height + 500;
			pessy.velocity.x = 0;
			FlxTween.tween(pessy, {y: 10}, 0.65, {ease: FlxEase.quadOut});
		}
		#end
	}

	override function destroy()
	{
		#if PSYCH_WATERMARKS
		if (_pessyTimer != null)
		{
			_pessyTimer.cancel();
			_pessyTimer = null;
		}
		if (pessy != null)
			FlxTween.cancelTweensOf(pessy);
		#end
		#if HSCRIPT_ALLOWED
		if (hscript != null)
		{
			if (hscript.exists('onDestroy')) hscript.call('onDestroy');
			hscript.destroy();
		}
		hscript = null;
		#end
		if (!finishedLoading)
			_loaded();
		super.destroy();
	}

	var finishedLoading:Bool = false;
	function onLoad()
	{
		_loaded();

		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		FlxG.camera.visible = false;
		MusicBeatState.switchState(target);
		transitioning = true;
		finishedLoading = true;
	}

	static function _loaded()
	{
	    mutex.acquire();
	    _loadGeneration++;
	    loaded = 0;
	    loadMax = 0;
	    initialThreadCompleted = true;
	    isIntrusive = false;
	    _dirPrepared = false;
	    for (bmp in requestedBitmaps)
	        if (bmp != null) bmp.dispose();
	    requestedBitmaps.clear();
	    for (snd in requestedSounds)
	        if (snd != null) MemoryManager.disposeSound(snd);
	    requestedSounds.clear();
	    reusedAssets.resize(0);
	    if (threadPool != null)
	    {
	        var pool:FixedThreadPool = threadPool;
	        threadPool = null;
	        try { pool.shutdown(); }
	        catch (e:Dynamic) { trace('LoadingState: pool shutdown error: $e'); }
	    }
	    mutex.release();

	    FlxTransitionableState.skipNextTransIn = true;
	}

	public static function checkLoaded(maxGpuUploads:Int = 0):Bool
	{
		var pendingBitmaps:Array<{file:String, bitmap:BitmapData}> = null;
		var pendingSounds:Array<{file:String, sound:Sound}> = null;
		var pendingReused:Array<String> = null;
		var hasMoreBitmaps:Bool = false;
		var done:Bool = false;

		mutex.acquire();
		try
		{
			var taken:Int = 0;
			var keysToRemove:Array<String> = null;
			for (file in requestedBitmaps.keys())
			{
				if (maxGpuUploads > 0 && taken >= maxGpuUploads)
				{
					hasMoreBitmaps = true;
					break;
				}
				if (pendingBitmaps == null)
				{
					pendingBitmaps = [];
					keysToRemove = [];
				}
				pendingBitmaps.push({file: file, bitmap: requestedBitmaps.get(file)});
				keysToRemove.push(file);
				taken++;
			}
			if (keysToRemove != null)
				for (k in keysToRemove)
					requestedBitmaps.remove(k);

			for (file => snd in requestedSounds)
			{
				if (pendingSounds == null) pendingSounds = [];
				pendingSounds.push({file: file, sound: snd});
			}
			if (pendingSounds != null)
				requestedSounds.clear();

			if (reusedAssets.length > 0)
			{
				pendingReused = reusedAssets.copy();
				reusedAssets.resize(0);
			}

			done = (!hasMoreBitmaps && loaded >= loadMax && initialThreadCompleted);
		}
		catch (e:Dynamic)
		{
			mutex.release();
			throw e;
		}
		mutex.release();

		if (pendingReused != null)
		{
			for (key in pendingReused)
			{
				Paths.trackAsset(key);
				if (!preloadedAssets.contains(key))
					preloadedAssets.push(key);
			}
		}

		if (pendingSounds != null)
		{
			for (entry in pendingSounds)
			{
				if (entry.sound == null || entry.file == null) continue;
				if (!Paths.currentTrackedSounds.exists(entry.file))
					Paths.currentTrackedSounds.set(entry.file, entry.sound);
				else if (Paths.currentTrackedSounds.get(entry.file) != entry.sound)
					MemoryManager.disposeSound(entry.sound);
				Paths.trackAsset(entry.file);
				if (!preloadedAssets.contains(entry.file))
					preloadedAssets.push(entry.file);
			}
		}

		if (pendingBitmaps != null)
		{
			for (entry in pendingBitmaps)
			{
				if (entry.bitmap == null || entry.file == null)
				{
					trace('failed to cache image ${entry.file}');
					continue;
				}
				var graph:FlxGraphic = Paths.cacheBitmap(entry.file, null, entry.bitmap, true);
				if (graph != null && !preloadedAssets.contains(entry.file))
					preloadedAssets.push(entry.file);
			}
		}

		return done;
	}

	public static function loadNextDirectory()
	{
		var directory:String = 'shared';
		var weekDir:String = StageData.forceNextDirectory;
		StageData.forceNextDirectory = null;

		if (weekDir != null && weekDir.length > 0 && weekDir != '') directory = weekDir;

		Paths.setCurrentLevel(directory);
		trace('Setting asset folder to ' + directory);
	}

	static var isIntrusive:Bool = false;
	static function getNextState(target:FlxState, stopMusic = false, intrusive:Bool = true):FlxState
	{
		#if !SHOW_LOADING_SCREEN
		intrusive = false;
		#end

		LoadingState.isIntrusive = intrusive;
		_startPool();
		if (!_dirPrepared) loadNextDirectory();
		_dirPrepared = false;

		if (intrusive)
			return new LoadingState(target, stopMusic);

		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		while (true)
		{
			if (checkLoaded(0))
			{
				_loaded();
				break;
			}
			else Sys.sleep(0.001);
		}
		return target;
	}

	static var imagesToPrepare:Array<String> = [];
	static var soundsToPrepare:Array<String> = [];
	static var musicToPrepare:Array<String> = [];
	static var songsToPrepare:Array<String> = [];
	static function isStale(gen:Int):Bool
	{
		mutex.acquire();
		var stale=(gen!=_loadGeneration);
		mutex.release();
		return stale;
	}

	public static function prepare(images:Array<String>=null,sounds:Array<String>=null,music:Array<String>=null)
	{
		mutex.acquire();
		if(images!=null) imagesToPrepare=imagesToPrepare.concat(images);
		if(sounds!=null) soundsToPrepare=soundsToPrepare.concat(sounds);
		if(music!=null) musicToPrepare=musicToPrepare.concat(music);
		mutex.release();
	}

	static var initialThreadCompleted:Bool = true;
	static var dontPreloadDefaultVoices:Bool = false;
	static function _startPool()
	{
	    mutex.acquire();
	    if (threadPool == null)
	    {
	        #if MULTITHREADED_LOADING
	        var maxThreads:Int = Std.int(Math.max(1, getCPUThreadsCount() - #if DISCORD_ALLOWED 2 #else 1 #end));
	        var threadCount:Int = maxThreads > 4 ? 4 : maxThreads;
	        #else
	        var threadCount:Int = 1;
	        #end
	        threadPool = new FixedThreadPool(threadCount);
	    }
	    mutex.release();
	}

	public static function prepareToSong()
	{
		preloadedAssets.resize(0);
		if(PlayState.SONG==null)
		{
			mutex.acquire();
			_loadGeneration++;
			imagesToPrepare=[];
			soundsToPrepare=[];
			musicToPrepare=[];
			songsToPrepare=[];
			loaded=0;
			loadMax=0;
			initialThreadCompleted=true;
			isIntrusive=false;
			mutex.release();
			return;
		}

		_startPool();
		loadNextDirectory();
		_dirPrepared=true;

		var imgSnapshot:Map<String,Bool>=[];
		for(k in Paths.currentTrackedAssets.keys())
			imgSnapshot.set(k,true);
		var sndSnapshot:Map<String,Bool>=[];
		for(k in Paths.currentTrackedSounds.keys())
			sndSnapshot.set(k,true);

		mutex.acquire();
		final gen:Int=++_loadGeneration;
		imagesToPrepare=[];
		soundsToPrepare=[];
		musicToPrepare=[];
		songsToPrepare=[];
		initialThreadCompleted=false;
		mutex.release();

		var threadsCompleted:Int = 0;
		var threadsMax:Int = 0;
		function completedThread()
		{
			mutex.acquire();
			if (gen != _loadGeneration)
			{
				mutex.release();
				return;
			}
			threadsCompleted++;
			var allDone:Bool = (threadsCompleted == threadsMax);
			mutex.release();

			if (allDone)
			{
				clearInvalids();
				startThreadsForGen(gen, imgSnapshot, sndSnapshot);
				mutex.acquire();
				if (gen == _loadGeneration) initialThreadCompleted = true;
				mutex.release();
			}
		}

		var song:SwagSong = PlayState.SONG;
		var folder:String = Paths.formatToSongPath(Song.loadedSongName);
		var runAsync:Bool = #if (SHOW_LOADING_SCREEN && MULTITHREADED_LOADING) ClientPrefs.data.loadingScreen #else false #end;

		new Future<Bool>(()->{
			try{
				if(isStale(gen)) return false;
				if(song.stage==null || song.stage.length<1)
					song.stage=StageData.vanillaSongStage(folder);

			var stageData:StageFile = StageData.getStageFile(song.stage);
			var isPixel:Bool = false;
			if (stageData != null)
			{
				if (stageData.stageUI != null && stageData.stageUI.trim().length > 0)
					isPixel = (stageData.stageUI == 'pixel' || stageData.stageUI.endsWith('-pixel'));
				else
					isPixel = (stageData.isPixelStage == true);

				var imgs:Array<String> = [];
				var snds:Array<String> = [];
				var mscs:Array<String> = [];
				if (stageData.preload != null)
				{
					for (asset in Reflect.fields(stageData.preload))
					{
						var filters:Int = Reflect.field(stageData.preload, asset);
						var clean:String = asset.trim();

						if (filters < 0 || StageData.validateVisibility(filters))
						{
							if (clean.startsWith('images/'))
								imgs.push(clean.substr('images/'.length));
							else if (clean.startsWith('sounds/'))
								snds.push(clean.substr('sounds/'.length));
							else if (clean.startsWith('music/'))
								mscs.push(clean.substr('music/'.length));
						}
					}
				}

				if (stageData.objects != null)
				{
					for (sprite in stageData.objects)
					{
						if (sprite.type == 'sprite' || sprite.type == 'animatedSprite')
							if ((sprite.filters < 0 || StageData.validateVisibility(sprite.filters)) && !imgs.contains(sprite.image))
								imgs.push(sprite.image);
					}
				}
				if(isStale(gen)) return false;
				prepare(imgs, snds, mscs);
			}

			var skinImgs:Array<String>=[];
			var baseSkin:String=Note.defaultNoteSkin;
			if(song.arrowSkin!=null && song.arrowSkin.length>1) baseSkin=song.arrowSkin;
			var skinPostfix:String=Note.getNoteSkinPostfix();
			var pixelPrefix:String=isPixel ? 'pixelUI/' : '';
			if(skinPostfix.length>0 && !Paths.fileExists('images/$pixelPrefix$baseSkin$skinPostfix.png',IMAGE))
				skinPostfix='';
			skinImgs.push(pixelPrefix+baseSkin+skinPostfix);
			if(isPixel) skinImgs.push(pixelPrefix+baseSkin+'ENDS'+skinPostfix);

			var noteSplash:String=NoteSplash.defaultNoteSplash;
			if(song.splashSkin!=null && song.splashSkin.length>0) noteSplash=song.splashSkin;
			else noteSplash+=NoteSplash.getSplashSkinPostfix();
			skinImgs.push(noteSplash);

			if(isStale(gen)) return false;
			prepare(skinImgs);

			try
			{
				var path:String=Paths.json('$folder/preload');
				var json:Dynamic=null;

				#if MODS_ALLOWED
				var moddyFile:String=Paths.modsJson('$folder/preload');
				if(FileSystem.exists(moddyFile)) json=Json.parse(File.getContent(moddyFile));
				else if(FileSystem.exists(path)) json=Json.parse(File.getContent(path));
				#else
				if(Assets.exists(path)) json=Json.parse(Assets.getText(path));
				#end

				if(json!=null)
				{
					var imgs:Array<String>=[];
					var snds:Array<String>=[];
					var mscs:Array<String>=[];
					for(asset in Reflect.fields(json))
					{
						var filters:Int=Reflect.field(json,asset);
						var clean:String=asset.trim();

						if(filters<0 || StageData.validateVisibility(filters))
						{
							if(clean.startsWith('images/')) imgs.push(clean.substr('images/'.length));
							else if(clean.startsWith('sounds/')) snds.push(clean.substr('sounds/'.length));
							else if(clean.startsWith('music/')) mscs.push(clean.substr('music/'.length));
						}
					}
					if(isStale(gen)) return false;
					prepare(imgs,snds,mscs);
				}
			}
			catch(e:Dynamic){}

			if(isStale(gen)) return false;
			mutex.acquire();
			if(gen==_loadGeneration)
			{
				songsToPrepare.push('$folder/Inst');
				dontPreloadDefaultVoices=false;
			}
			mutex.release();

			var player1:String=song.player1;
			var player2:String=song.player2;
			var gfVersion:String=song.gfVersion;
			var prefixVocals:String=song.needsVoices ? '$folder/Voices' : null;
			if(gfVersion==null) gfVersion='gf';

			preloadCharacter(player1,prefixVocals,true,gen);
			if(isStale(gen)) return false;
			if(!dontPreloadDefaultVoices && prefixVocals!=null)
			{
				var toPush:Array<String>=[];
				if(Paths.fileExists('$prefixVocals-Player.${Paths.SOUND_EXT}',SOUND,false,'songs') && Paths.fileExists('$prefixVocals-Opponent.${Paths.SOUND_EXT}',SOUND,false,'songs'))
				{
					toPush.push('$prefixVocals-Player');
					toPush.push('$prefixVocals-Opponent');
				}
				else if(Paths.fileExists('$prefixVocals.${Paths.SOUND_EXT}',SOUND,false,'songs'))
					toPush.push(prefixVocals);

				if(toPush.length>0)
				{
					mutex.acquire();
					if(gen==_loadGeneration)
						for(s in toPush) songsToPrepare.push(s);
					mutex.release();
				}
			}

			var extraChars:Array<{char:String,vocals:String}>=[];
			if(player2!=player1) extraChars.push({char:player2,vocals:prefixVocals});
			if((stageData==null || !stageData.hide_girlfriend) && gfVersion!=player2 && gfVersion!=player1)
				extraChars.push({char:gfVersion,vocals:null});

			threadsMax=extraChars.length;
			if(threadsMax==0)
			{
				if(isStale(gen)) return false;
				clearInvalids();
				startThreadsForGen(gen,imgSnapshot,sndSnapshot);
				mutex.acquire();
				if(gen==_loadGeneration) initialThreadCompleted=true;
				mutex.release();
			}
			else
			{
				mutex.acquire();
				var pool:FixedThreadPool=(gen==_loadGeneration) ? threadPool : null;
				mutex.release();
				if(pool==null) return false;

				for(entry in extraChars)
				{
					pool.run(()->{
						if(!isStale(gen))
							try{preloadCharacter(entry.char,entry.vocals,false,gen);}catch(e:Dynamic){}
						completedThread();
					});
				}
			}
			}catch(e:Dynamic){
				trace('LoadingState: prepareToSong error: $e');
				mutex.acquire();
				if(gen==_loadGeneration) initialThreadCompleted=true;
				mutex.release();
			}
			return true;
		},runAsync)
		.onError((err:Dynamic)->{
			trace('ERROR! while preparing song: $err');
			mutex.acquire();
			if(gen==_loadGeneration) initialThreadCompleted=true;
			mutex.release();
		});
	}

	public static function clearInvalids()
	{
		clearInvalidFrom(imagesToPrepare, 'images', '.png', IMAGE);
		clearInvalidFrom(soundsToPrepare, 'sounds', '.${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(musicToPrepare, 'music', '.${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(songsToPrepare, 'songs', '.${Paths.SOUND_EXT}', SOUND, 'songs');

		for (arr in [imagesToPrepare, soundsToPrepare, musicToPrepare, songsToPrepare])
			while (arr.contains(null))
				arr.remove(null);
	}

	static function clearInvalidFrom(arr:Array<String>, prefix:String, ext:String, type:AssetType, ?parentFolder:String = null)
	{
		for (folder in arr.copy())
		{
			if (folder == null) continue;
			var nam:String = folder.trim();
			if (nam.endsWith('/'))
			{
				for (subfolder in Mods.directoriesWithFile(Paths.getSharedPath(), '$prefix/$nam'))
				{
					for (file in FileSystem.readDirectory(subfolder))
					{
						if (file.endsWith(ext))
						{
							var toAdd:String = nam + haxe.io.Path.withoutExtension(file);
							if (!arr.contains(toAdd)) arr.push(toAdd);
						}
					}
				}
			}
		}

		var seen:Map<String, Bool> = new Map();
		var i:Int = 0;
		while (i < arr.length)
		{
			var member:String = arr[i];
			if (member == null || seen.exists(member) || member.endsWith('/'))
			{
				arr.splice(i, 1);
				continue;
			}

			var myKey = '$prefix/$member$ext';
			if (parentFolder == 'songs') myKey = '$member$ext';

			if (!Paths.fileExists(myKey, type, false, parentFolder))
			{
				arr.splice(i, 1);
				trace('Removed invalid $prefix: $member');
			}
			else
			{
				seen.set(member, true);
				i++;
			}
		}
	}

	public static function startThreads()
	{
		var imgSnapshot:Map<String, Bool> = [];
		for (k in Paths.currentTrackedAssets.keys()) imgSnapshot.set(k, true);
		var sndSnapshot:Map<String, Bool> = [];
		for (k in Paths.currentTrackedSounds.keys()) sndSnapshot.set(k, true);
		mutex.acquire();
		var gen:Int = _loadGeneration;
		mutex.release();
		startThreadsForGen(gen, imgSnapshot, sndSnapshot);
	}

	static function startThreadsForGen(gen:Int,imgSnapshot:Map<String,Bool>,sndSnapshot:Map<String,Bool>)
	{
		mutex.acquire();
		if(gen!=_loadGeneration)
		{
			mutex.release();
			return;
		}
		var snds=soundsToPrepare.copy();
		var mscs=musicToPrepare.copy();
		var sngs=songsToPrepare.copy();
		var imgs=imagesToPrepare.copy();
		loadMax=imgs.length+snds.length+mscs.length+sngs.length;
		loaded=0;
		mutex.release();

		_startPool();
		for(sound in snds) initThread(()->preloadSound('sounds/$sound',null,true,gen,sndSnapshot),'sound $sound',gen);
		for(music in mscs) initThread(()->preloadSound('music/$music',null,true,gen,sndSnapshot),'music $music',gen);
		for(song in sngs) initThread(()->preloadSound(song,'songs',true,gen,sndSnapshot),'song $song',gen);
		for(image in imgs) initThread(()->preloadGraphic(image,gen,imgSnapshot),'image $image',gen);
	}

	static function initThread(func:Void->Dynamic, traceData:String, gen:Int)
{
    mutex.acquire();
    if (gen != _loadGeneration || threadPool == null)
    {
        mutex.release();
        return;
    }
    var pool:FixedThreadPool = threadPool;
    pool.run(() -> {
        mutex.acquire();
        var cancelled:Bool = (gen != _loadGeneration);
        mutex.release();
        if (cancelled) return;

        try { func(); }
        catch (e:Dynamic) { trace('ERROR! fail on preloading $traceData: $e'); }

        mutex.acquire();
        if (gen == _loadGeneration) loaded++;
        mutex.release();
    });
    mutex.release();
}

	private static function preloadCharacter(char:String,?prefixVocals:String,isPlayer1:Bool=false,gen:Int=-1)
	{
		try
		{
			var path:String=Paths.getPath('characters/$char.json',TEXT);
			#if MODS_ALLOWED
			var character:Dynamic=Json.parse(File.getContent(path));
			#else
			var character:Dynamic=Json.parse(Assets.getText(path));
			#end

			var isAnimateAtlas:Bool=false;
			var img:String=character.image;
			img=img.trim();
			#if flxanimate
			var animToFind:String=Paths.getPath('images/$img/Animation.json',TEXT);
			if(#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
				isAnimateAtlas=true;
			#end

			if(!isAnimateAtlas)
			{
				var split:Array<String>=img.split(',');
				mutex.acquire();
				if(gen<0 || gen==_loadGeneration)
					for(file in split) imagesToPrepare.push(file.trim());
				mutex.release();
			}
			#if flxanimate
			else
			{
				for(i in 0...10)
				{
					var st:String=(i==0) ? '' : '$i';
					if(Paths.fileExists('images/$img/spritemap$st.png',IMAGE))
					{
						mutex.acquire();
						if(gen<0 || gen==_loadGeneration)
							imagesToPrepare.push('$img/spritemap$st');
						mutex.release();
						break;
					}
				}
			}
			#end

			if(prefixVocals!=null && character.vocals_file!=null && character.vocals_file.length>0)
			{
				mutex.acquire();
				if(gen<0 || gen==_loadGeneration)
				{
					songsToPrepare.push(prefixVocals+"-"+character.vocals_file);
					if(isPlayer1) dontPreloadDefaultVoices=true;
				}
				mutex.release();
			}
		}
		catch(e:haxe.Exception)
		{
			trace(e.details());
		}
	}

	static function preloadSound(key:String, ?path:String, ?modsAllowed:Bool = true, gen:Int = 0, ?sndSnapshot:Map<String, Bool>):Null<Sound>
	{
		var file:String = Paths.getPath(Language.getFileTranslation(key) + '.${Paths.SOUND_EXT}', SOUND, path, modsAllowed);

		if (sndSnapshot != null && sndSnapshot.exists(file))
		{
			mutex.acquire();
			if (gen == _loadGeneration) reusedAssets.push(file);
			mutex.release();
			return null;
		}

		mutex.acquire();
		var skip:Bool = (gen != _loadGeneration) || requestedSounds.exists(file);
		mutex.release();
		if (skip) return null;

		if (#if sys FileSystem.exists(file) || #end OpenFlAssets.exists(file, SOUND))
		{
			var sound:Sound = #if sys Sound.fromFile(file) #else OpenFlAssets.getSound(file, false) #end;
			if (sound != null)
			{
				mutex.acquire();
				if (gen != _loadGeneration || requestedSounds.exists(file))
				{
					mutex.release();
					MemoryManager.disposeSound(sound);
					return null;
				}
				requestedSounds.set(file, sound);
				mutex.release();
			}
			return sound;
		}
		return null;
	}

	static function preloadGraphic(key:String, gen:Int = 0, ?imgSnapshot:Map<String, Bool>):Null<BitmapData>
	{
		try
		{
			var requestKey:String = 'images/$key';
			#if TRANSLATIONS_ALLOWED requestKey = Language.getFileTranslation(requestKey); #end
			if (requestKey.lastIndexOf('.') < 0) requestKey += '.png';

			var file:String = Paths.getPath(requestKey, IMAGE);
			if (imgSnapshot != null && imgSnapshot.exists(file))
			{
				mutex.acquire();
				if (gen == _loadGeneration) reusedAssets.push(file);
				mutex.release();
				return null;
			}

			mutex.acquire();
			var skip:Bool = (gen != _loadGeneration) || requestedBitmaps.exists(file);
			mutex.release();
			if (skip) return null;

			if (#if sys FileSystem.exists(file) || #end OpenFlAssets.exists(file, IMAGE))
			{
				#if sys
				var bitmap:BitmapData = BitmapData.fromFile(file);
				#else
				var bitmap:BitmapData = OpenFlAssets.getBitmapData(file, false);
				#end

				mutex.acquire();
				if (gen != _loadGeneration || requestedBitmaps.exists(file))
				{
					var prev:BitmapData = (gen == _loadGeneration) ? requestedBitmaps.get(file) : null;
					mutex.release();
					if (bitmap != null && bitmap != prev) bitmap.dispose();
					return prev;
				}
				requestedBitmaps.set(file, bitmap);
				mutex.release();
				return bitmap;
			}
		}
		catch (e:haxe.Exception)
		{
			trace('ERROR! fail on preloading image $key');
		}
		return null;
	}

	#if cpp
	@:functionCode('
		return std::thread::hardware_concurrency();
	')
	@:noCompletion
	public static function getCPUThreadsCount():Int
	{
		return -1;
	}
	#end
}