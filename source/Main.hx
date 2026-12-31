package;

#if android
import android.content.Context;
#end

import debug.FPSCounter;

import flixel.graphics.FlxGraphic;
import flixel.FlxGame;
import flixel.FlxState;
import haxe.io.Path;
import openfl.Assets;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.display.StageScaleMode;
import lime.app.Application;
import states.TitleState;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import psychlua.HScript.HScriptInfos;
import openfl.text.TextField;
import openfl.text.TextFormat;
#end

#if (linux || mac)
import lime.graphics.Image;
#end

#if desktop
import backend.ALSoftConfig;
#end

#if CRASH_HANDLER
import openfl.events.UncaughtErrorEvent;
import haxe.CallStack;
#end

import backend.Highscore;

#if (linux && !debug)
@:cppInclude('./external/gamemode_client.h')
@:cppFileCode('#define GAMEMODE_AUTO')
#end

class Main extends Sprite
{
	public static final game = {
		width: 1280,
		height: 720,
		initialState: TitleState,
		framerate: 60,
		skipSplash: true,
		startFullscreen: false
	};

	public static var fpsVar:FPSCounter;
	#if HSCRIPT_ALLOWED
	static var _scriptErrTxt:TextField;
	static var _scriptErrGen:Int=0;
	#end

	public static function main():Void
	{
		Lib.current.addChild(new Main());
	}

	public function new()
	{
		super();

		#if (cpp && windows)
		backend.Native.fixScaling();
		#end

		#if android
		Sys.setCwd(Path.addTrailingSlash(Context.getExternalFilesDir()));
		#elseif ios
		Sys.setCwd(lime.system.System.applicationStorageDirectory);
		#end
		#if VIDEOS_ALLOWED
		hxvlc.util.Handle.initAsync(#if (hxvlc >= "1.8.0") [
			'--no-lua',
			'--no-osd',
			'--no-video-title-show',
			'--no-stats',
			'--no-metadata-network-access',
			'--avcodec-threads=0',
			'--drop-late-frames'
		] #end);
		#end

		#if LUA_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		FlxG.save.bind('funkin', CoolUtil.getSavePath());
		Highscore.load();

		#if HSCRIPT_ALLOWED
		function formatIrisDebug(prefix:String, color:FlxColor, x:Dynamic, ?pos:haxe.PosInfos):Void
		{
			var newPos:HScriptInfos = cast pos;
			if (newPos == null) return;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '') + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true)
			{
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true)
				msgInfo += '${newPos.lineNumber}:';
			msgInfo += ' $x';
			if(PlayState.instance!=null)
				PlayState.instance.addTextToDebug('$prefix: $msgInfo',color);
			else
				showScriptError('$prefix: $msgInfo',color);
		}

		Iris.warn = function(x, ?pos:haxe.PosInfos) { Iris.logLevel(WARN, x, pos); formatIrisDebug('WARNING', FlxColor.YELLOW, x, pos); };
		Iris.error = function(x, ?pos:haxe.PosInfos) { Iris.logLevel(ERROR, x, pos); formatIrisDebug('ERROR', FlxColor.RED, x, pos); };
		Iris.fatal = function(x, ?pos:haxe.PosInfos) { Iris.logLevel(FATAL, x, pos); formatIrisDebug('FATAL', FlxColor.RED, x, pos); };
		#end

		#if LUA_ALLOWED Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(psychlua.CallbackHandler.call)); #end
		Controls.instance = new Controls();
		ClientPrefs.loadDefaultKeys();
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end
		addChild(new FlxGame(game.width, game.height, game.initialState, game.framerate, game.framerate, game.skipSplash, game.startFullscreen));

		#if !mobile
		fpsVar = new FPSCounter(10, 3, 0xFFFFFF);
		addChild(fpsVar);
		Lib.current.stage.align = "tl";
		Lib.current.stage.scaleMode = StageScaleMode.NO_SCALE;
		if(fpsVar != null) {
			fpsVar.visible = ClientPrefs.data.showFPS;
		}
		#end

		#if (linux || mac)
		var icon = Image.fromFile("icon.png");
		Lib.current.stage.window.setIcon(icon);
		#end

		#if html5
		FlxG.autoPause = false;
		FlxG.mouse.visible = false;
		#end

		FlxG.fixedTimestep = false;
		FlxG.game.focusLostFramerate = 15;
		FlxG.keys.preventDefaultKeys = [TAB];

		#if CRASH_HANDLER
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onCrash);
		#end

		#if DISCORD_ALLOWED
		DiscordClient.prepare();
		#end

		FlxG.signals.gameResized.add(function (w, h) {
		     if (FlxG.cameras != null) {
			   for (cam in FlxG.cameras.list) {
				if (cam != null && cam.filters != null)
					resetSpriteCache(cam.flashSprite);
			   }
			}

			if (FlxG.game != null)
			resetSpriteCache(FlxG.game);
		});
	}

	#if HSCRIPT_ALLOWED
	static function showScriptError(msg:String,color:FlxColor):Void
	{
		if(Lib.current==null) return;
		if(_scriptErrTxt==null)
		{
			_scriptErrTxt=new TextField();
			_scriptErrTxt.x=10;
			_scriptErrTxt.y=45;
			_scriptErrTxt.width=1260;
			_scriptErrTxt.height=240;
			_scriptErrTxt.multiline=true;
			_scriptErrTxt.wordWrap=true;
			_scriptErrTxt.selectable=false;
			_scriptErrTxt.mouseEnabled=false;
			_scriptErrTxt.background=true;
			_scriptErrTxt.backgroundColor=0x000000;
			_scriptErrTxt.alpha=0.85;
			_scriptErrTxt.defaultTextFormat=new TextFormat("_sans",14,0xFFFFFF,true);
			Lib.current.addChild(_scriptErrTxt);
		}
		_scriptErrTxt.textColor=color.to24Bit();
		_scriptErrTxt.text=msg+'\n'+_scriptErrTxt.text;
		if(_scriptErrTxt.text.length>1500) _scriptErrTxt.text=_scriptErrTxt.text.substr(0,1500);
		_scriptErrTxt.visible=true;
		var gen=++_scriptErrGen;
		haxe.Timer.delay(function(){
			if(_scriptErrGen==gen && _scriptErrTxt!=null)
			{
				_scriptErrTxt.text='';
				_scriptErrTxt.visible=false;
			}
		},6000);
	}
	#end

	static function resetSpriteCache(sprite:Sprite):Void {

		@:privateAccess {
			try { if (sprite.__cacheBitmapData != null) sprite.__cacheBitmapData.dispose(); } catch (_:Dynamic) {}
			try { if (sprite.__cacheBitmapData2 != null) sprite.__cacheBitmapData2.dispose(); } catch (_:Dynamic) {}
			try { if (sprite.__cacheBitmapData3 != null) sprite.__cacheBitmapData3.dispose(); } catch (_:Dynamic) {}
			sprite.__cacheBitmap = null;
			sprite.__cacheBitmapData = null;
			sprite.__cacheBitmapData2 = null;
			sprite.__cacheBitmapData3 = null;
		}
	}

	#if CRASH_HANDLER
	function onCrash(e:UncaughtErrorEvent):Void
	{
		var errMsg:String = "";
		var path:String;
		var callStack:Array<StackItem> = CallStack.exceptionStack(true);
		var dateNow:String = Date.now().toString();

		dateNow = dateNow.replace(" ", "_");
		dateNow = dateNow.replace(":", "'");

		path = "./crash/PsychEngineResurrection_" + dateNow + ".txt";

		for (stackItem in callStack)
		{
			switch (stackItem)
			{
				case FilePos(s, file, line, column):
					errMsg += file + " (line " + line + ")\n";
				default:
					Sys.println(stackItem);
			}
		}

		errMsg += "\nUncaught Error: " + e.error;

		#if officialBuild
		errMsg += "\nPlease report this error to the GitHub page: https://github.com/zokxy/FNF-PsychEngine-Resurrection/issues";
		#end
		errMsg += "\n\n> Crash Handler written by: sqirra-rng";

		Sys.println(errMsg);
		try
		{
			if (!FileSystem.exists("./crash/"))
				FileSystem.createDirectory("./crash/");

			File.saveContent(path, errMsg + "\n");
			Sys.println("Crash dump saved in " + Path.normalize(path));
		}
		catch (saveErr:Dynamic)
		{
			Sys.println("Failed to write crash dump: " + saveErr);
		}

		Application.current.window.alert(errMsg, "Error!");
		#if DISCORD_ALLOWED
		DiscordClient.shutdown();
		#end
		Sys.exit(1);
	}
	#end
}