package backend;

import openfl.utils.Assets;
import lime.utils.Assets as LimeAssets;
import flixel.math.FlxMath;

class CoolUtil
{
	#if target.threaded
	static var _updateMutex:sys.thread.Mutex = new sys.thread.Mutex();
	static var _updateToken:Int = 0;
	static var _pendingToken:Int = -1;
	static var _pendingUpdateVer:String = null;
	static var _pendingUpdateCb:String->Void = null;
	static var _pendingOriginState:flixel.FlxState = null;
	static var _updatePollBound:Bool = false;

	static function pollUpdateResult():Void
	{
		var ver:String = null;
		var cb:String->Void = null;
		var origin:flixel.FlxState = null;
		var latest:Bool = false;

		_updateMutex.acquire();
		if (_pendingUpdateVer != null)
		{
			ver = _pendingUpdateVer;
			cb = _pendingUpdateCb;
			origin = _pendingOriginState;
			latest = (_pendingToken == _updateToken);
			_pendingUpdateVer = null;
			_pendingUpdateCb = null;
			_pendingOriginState = null;
		}
		_updateMutex.release();

		if (ver != null)
		{
			if (latest)
			{
				_updatePollBound = false;
				FlxG.signals.preUpdate.remove(pollUpdateResult);
			}
			if (ver.length > 0)
			{
				substates.OutdatedSubState.updateVersion = ver;
				if (cb != null && FlxG.state == origin)
					cb(ver);
			}
		}
	}
	#end

	public static function checkForUpdates(url:String = null, ?onResult:String->Void):String
	{
		if (url == null || url.length == 0)
			url = "https://raw.githubusercontent.com/zokxy/FNF-PsychEngine-Resurrection/main/gitVersion.txt";

		var version = states.MainMenuState.resurrectionVersion.trim();
		if (!ClientPrefs.data.checkForUpdates)
			return version;

		#if target.threaded
		var originState:flixel.FlxState = FlxG.state;
		_updateMutex.acquire();
		final token:Int = ++_updateToken;
		_pendingUpdateVer = null;
		_pendingUpdateCb = onResult;
		_pendingOriginState = originState;
		_updateMutex.release();

		if (!_updatePollBound)
		{
			_updatePollBound = true;
			FlxG.signals.preUpdate.add(pollUpdateResult);
		}

		sys.thread.Thread.create(function()
		{
			var found:String = '';
			var http = new haxe.Http(url);
			http.onData = function(data:String)
			{
				var newVersion = data.split('\n')[0].trim();
				if (newVersion.length > 0 && newVersion != version)
					found = newVersion;
			};
			http.onError = function(error) trace('Update check error: $error');
			try { http.request(); } catch (e:Dynamic) { trace('Update check failed: $e'); }

			_updateMutex.acquire();
			if (token == _updateToken)
			{
				_pendingToken = token;
				_pendingUpdateVer = found;
			}
			_updateMutex.release();
		});
		#else
		var http = new haxe.Http(url);
		http.onData = function(data:String)
		{
			var newVersion = data.split('\n')[0].trim();
			if (newVersion.length > 0 && newVersion != version)
			{
				substates.OutdatedSubState.updateVersion = newVersion;
				if (onResult != null) onResult(newVersion);
			}
		};
		http.onError = function(error) trace('Update check error: $error');
		try { http.request(); } catch (e:Dynamic) { trace('Update check failed: $e'); }
		#end
		return version;
	}
	
	inline public static function quantize(f:Float, snap:Float){
		// changed so this actually works lol
		var m:Float = Math.fround(f * snap);
		//trace(snap);
		return (m / snap);
	}

	inline public static function capitalize(text:String)
		return text.charAt(0).toUpperCase() + text.substr(1).toLowerCase();

	inline public static function coolTextFile(path:String):Array<String>
	{
		var daList:String = null;
		#if (sys && MODS_ALLOWED)
		if(FileSystem.exists(path)) daList = File.getContent(path);
		#else
		if(Assets.exists(path)) daList = Assets.getText(path);
		#end
		return daList != null ? listFromString(daList) : [];
	}

	inline public static function colorFromString(color:String):FlxColor
	{
		var hideChars = ~/[\t\n\r]/;
		var color:String = hideChars.split(color).join('').trim();
		if(color.startsWith('0x')) color = color.substring(color.length - 6);

		var colorNum:Null<FlxColor> = FlxColor.fromString(color);
		if(colorNum == null) colorNum = FlxColor.fromString('#$color');
		return colorNum != null ? colorNum : FlxColor.WHITE;
	}

	inline public static function listFromString(string:String):Array<String>
	{
		var daList:Array<String> = [];
		daList = string.trim().split('\n');

		for (i in 0...daList.length)
			daList[i] = daList[i].trim();

		return daList;
	}

	public static function floorDecimal(value:Float, decimals:Int):Float
	{
		if(decimals < 1)
			return Math.floor(value);

		return Math.floor(value * Math.pow(10, decimals)) / Math.pow(10, decimals);
	}

	public static inline function expLerp(a:Float, b:Float, decay:Float, ?elapsed:Float):Float
	{
		var dt = elapsed != null ? elapsed : FlxG.elapsed;
		return b + (a - b) * Math.exp(-decay * dt);
	}

	public static inline function fpsLerp(a:Float, b:Float, ratio:Float, ?elapsed:Float):Float
	{
		if (ratio <= 0) return a;
		if (ratio >= 1) return b;
		var dt = elapsed != null ? elapsed : FlxG.elapsed;
		return FlxMath.lerp(a, b, 1 - Math.pow(1 - ratio, dt * 60));
	}

	inline public static function dominantColor(sprite:flixel.FlxSprite):Int
	{
		if (sprite == null || sprite.pixels == null || sprite.pixels.image == null)
			return FlxColor.WHITE;

		var step = Std.int(Math.max(1, Math.min(sprite.frameWidth, sprite.frameHeight) / 32));
		var countByColor:Map<Int, Int> = [];
		var col = 0;
		while (col < sprite.frameWidth)
		{
			var row = 0;
			while (row < sprite.frameHeight)
			{
				var color:FlxColor = sprite.pixels.getPixel32(col, row);
				if (color.alphaFloat > 0.05)
				{
					var rgb = FlxColor.fromRGB(color.red, color.green, color.blue, 255);
					countByColor[rgb] = countByColor.exists(rgb) ? countByColor[rgb] + 1 : 1;
				}
				row += step;
			}
			col += step;
		}

		var maxCount = 0;
		var maxKey:Int = FlxColor.WHITE;
		countByColor[FlxColor.BLACK] = 0;
		for (key => count in countByColor)
		{
			if (count >= maxCount)
			{
				maxCount = count;
				maxKey = key;
			}
		}
		return maxKey;
	}

	inline public static function numberArray(max:Int, ?min = 0):Array<Int>
	{
		var dumbArray:Array<Int> = [];
		for (i in min...max) dumbArray.push(i);

		return dumbArray;
	}

	inline public static function browserLoad(site:String) {
		#if linux
		Sys.command('/usr/bin/xdg-open', [site]);
		#else
		FlxG.openURL(site);
		#end
	}

	inline public static function openFolder(folder:String, absolute:Bool = false)
	{
		#if sys
		if (!absolute) folder = Sys.getCwd() + folder;

		#if windows
		folder = folder.replace('/', '\\');
		if (folder.endsWith('\\')) folder = folder.substr(0, folder.length - 1);
		Sys.command('explorer.exe', [folder]);
		#elseif mac
		if (folder.endsWith('/')) folder = folder.substr(0, folder.length - 1);
		Sys.command('open', [folder]);
		#else
		if (folder.endsWith('/')) folder = folder.substr(0, folder.length - 1);
		Sys.command('/usr/bin/xdg-open', [folder]);
		#end
		#else
		FlxG.error("Platform is not supported for CoolUtil.openFolder");
		#end
	}

	/**
		Helper Function to Fix Save Files for Flixel 5

		-- EDIT: [November 29, 2023] --

		this function is used to get the save path, period.
		since newer flixel versions are being enforced anyways.
		@crowplexus
	**/
	@:access(flixel.util.FlxSave.validate)
	inline public static function getSavePath():String {
		final company:String = FlxG.stage.application.meta.get('company');
		// #if (flixel < "5.0.0") return company; #else
		return '${company}/${flixel.util.FlxSave.validate(FlxG.stage.application.meta.get('file'))}';
		// #end
	}

	public static function setTextBorderFromString(text:FlxText, border:String)
	{
		switch(border.toLowerCase().trim())
		{
			case 'shadow':
				text.borderStyle = SHADOW;
			case 'outline':
				text.borderStyle = OUTLINE;
			case 'outline_fast', 'outlinefast':
				text.borderStyle = OUTLINE_FAST;
			default:
				text.borderStyle = NONE;
		}
	}
}
