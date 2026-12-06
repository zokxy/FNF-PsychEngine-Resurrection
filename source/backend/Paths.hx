package backend;

import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;
import flixel.system.FlxAssets;

import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import openfl.system.System;
import openfl.geom.Rectangle;

import lime.utils.Assets;
import flash.media.Sound;

import haxe.Json;


#if MODS_ALLOWED
import backend.Mods;
#end

@:access(openfl.display.BitmapData)
class Paths
{
	inline public static var SOUND_EXT = #if web "mp3" #else "ogg" #end;
	inline public static var VIDEO_EXT = "mp4";

	public static function excludeAsset(key:String) {
		if (!dumpExclusions.contains(key))
			dumpExclusions.push(key);
	}

	public static var dumpExclusions:Array<String> = ['assets/shared/music/freakyMenu.$SOUND_EXT'];
	public static function clearUnusedMemory()
	{
		var toRemove:Array<String> = [];
		for (key in currentTrackedAssets.keys())
		{
			if (!_localTrackedSet.exists(key) && !localTrackedAssets.contains(key) && !dumpExclusions.contains(key))
				toRemove.push(key);
		}

		for (key in toRemove)
		{
			var obj:FlxGraphic = currentTrackedAssets.get(key);
			currentTrackedAssets.remove(key);
			if (obj != null)
				MemoryManager.disposeGraphic(obj, key);
		}

		MemoryManager.collect(true);
	}

	public static var localTrackedAssets:Array<String> = [];
	static var _localTrackedSet:Map<String, Bool> = [];

	public static inline function trackAsset(key:String):Void
	{
		if (!_localTrackedSet.exists(key))
		{
			_localTrackedSet.set(key, true);
			localTrackedAssets.push(key);
		}
	}

	@:access(flixel.system.frontEnds.BitmapFrontEnd._cache)
	public static function clearStoredMemory()
	{
		@:privateAccess
		{
			var unusedGraphics:Array<String> = [];
			for (key in FlxG.bitmap._cache.keys())
			{
				var obj = FlxG.bitmap._cache.get(key);
				if (obj != null && !currentTrackedAssets.exists(key) && !obj.persist)
					unusedGraphics.push(key);
			}
			for (key in unusedGraphics)
			{
				var obj = FlxG.bitmap._cache.get(key);
				if (obj != null)
					MemoryManager.disposeGraphic(obj, key);
			}
		}

		var unusedSounds:Array<String> = [];
		for (key => asset in currentTrackedSounds)
		{
			if (asset != null && !_localTrackedSet.exists(key) && !localTrackedAssets.contains(key) && !dumpExclusions.contains(key))
				unusedSounds.push(key);
		}
		for (key in unusedSounds)
		{
			var asset = currentTrackedSounds.get(key);
			currentTrackedSounds.remove(key);
			if (asset != null)
				MemoryManager.disposeSound(asset, key);
		}

		localTrackedAssets = [];
		_localTrackedSet.clear();
		#if !html5 openfl.utils.Assets.cache.clear("songs"); #end
	}

	public static function freeGraphicsFromMemory()
	{
		var protectedGfx:Array<FlxGraphic> = [];
		function checkForGraphics(spr:Dynamic)
		{
			if (spr == null) return;
			if (Std.isOfType(spr, flixel.group.FlxGroup.FlxTypedGroup))
			{
				var grp:flixel.group.FlxGroup.FlxTypedGroup<Dynamic> = cast spr;
				for (member in grp.members) checkForGraphics(member);
				return;
			}
			if (Std.isOfType(spr, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
			{
				var sgrp:flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<Dynamic> = cast spr;
				for (member in sgrp.members) checkForGraphics(member);
				return;
			}
			if (Std.isOfType(spr, FlxSprite))
			{
				var gfx:FlxGraphic = cast(spr, FlxSprite).graphic;
				if (gfx != null) protectedGfx.push(gfx);
			}
		}

		for (member in FlxG.state.members)
			checkForGraphics(member);

		if(FlxG.state.subState != null)
			for (member in FlxG.state.subState.members)
				checkForGraphics(member);

		var toRemove:Array<String> = [];
		for (key in currentTrackedAssets.keys())
		{
			if (!dumpExclusions.contains(key))
			{
				var graphic:FlxGraphic = currentTrackedAssets.get(key);
				if (!protectedGfx.contains(graphic))
					toRemove.push(key);
			}
		}

		for (key in toRemove)
		{
			var graphic:FlxGraphic = currentTrackedAssets.get(key);
			currentTrackedAssets.remove(key);
			if (graphic != null)
				MemoryManager.disposeGraphic(graphic, key);
		}
	}


	static public var currentLevel:String;
	static public function setCurrentLevel(name:String)
		currentLevel = name.toLowerCase();

	public static function getPath(file:String, ?type:AssetType = TEXT, ?parentfolder:String, ?modsAllowed:Bool = true):String
	{
		#if MODS_ALLOWED
		if(modsAllowed)
		{
			var customFile:String = file;
			if (parentfolder != null) customFile = '$parentfolder/$file';

			var modded:String = modFolders(customFile);
			if(FileSystem.exists(modded)) return modded;
		}
		#end

		if (parentfolder != null)
			return getFolderPath(file, parentfolder);

		if (currentLevel != null && currentLevel != 'shared')
		{
			var levelPath = getFolderPath(file, currentLevel);
			if (OpenFlAssets.exists(levelPath, type))
				return levelPath;
		}
		return getSharedPath(file);
	}

	inline static public function getFolderPath(file:String, folder = "shared")
		return 'assets/$folder/$file';

	inline public static function getSharedPath(file:String = '')
		return 'assets/shared/$file';

	inline static public function txt(key:String, ?folder:String)
		return getPath('data/$key.txt', TEXT, folder, true);

	inline static public function xml(key:String, ?folder:String)
		return getPath('data/$key.xml', TEXT, folder, true);

	inline static public function json(key:String, ?folder:String)
		return getPath('data/$key.json', TEXT, folder, true);

	inline static public function shaderFragment(key:String, ?folder:String)
		return getPath('shaders/$key.frag', TEXT, folder, true);

	inline static public function shaderVertex(key:String, ?folder:String)
		return getPath('shaders/$key.vert', TEXT, folder, true);

	inline static public function lua(key:String, ?folder:String)
		return getPath('$key.lua', TEXT, folder, true);

	static public function video(key:String)
	{
		#if MODS_ALLOWED
		var file:String = modsVideo(key);
		if(FileSystem.exists(file)) return file;
		#end
		return 'assets/videos/$key.$VIDEO_EXT';
	}

	inline static public function sound(key:String, ?modsAllowed:Bool = true):Sound
		return returnSound('sounds/$key', modsAllowed);

	inline static public function music(key:String, ?modsAllowed:Bool = true):Sound
		return returnSound('music/$key', modsAllowed);

	inline static public function inst(song:String, ?modsAllowed:Bool = true):Sound
		return returnSound('${formatToSongPath(song)}/Inst', 'songs', modsAllowed);

	inline static public function voices(song:String, postfix:String = null, ?modsAllowed:Bool = true):Sound
	{
		var songKey:String = '${formatToSongPath(song)}/Voices';
		if(postfix != null) songKey += '-' + postfix;
		//trace('songKey test: $songKey');
		return returnSound(songKey, 'songs', modsAllowed, false);
	}

	inline static public function soundRandom(key:String, min:Int, max:Int, ?modsAllowed:Bool = true)
		return sound(key + FlxG.random.int(min, max), modsAllowed);

	public static var currentTrackedAssets:Map<String, FlxGraphic> = [];
	static public function image(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxGraphic
	{
		key = Language.getFileTranslation('images/$key') + '.png';
		var bitmap:BitmapData = null;
		if (currentTrackedAssets.exists(key))
		{
			trackAsset(key);
			return currentTrackedAssets.get(key);
		}
		return cacheBitmap(key, parentFolder, bitmap, allowGPU);
	}

	public static function cacheBitmap(key:String, ?parentFolder:String = null, ?bitmap:BitmapData, ?allowGPU:Bool = true):FlxGraphic
	{
		var existing:FlxGraphic = FlxG.bitmap.get(key);
		if (existing != null && !existing.isDestroyed && existing.bitmap != null)
		{
			if (bitmap != null && existing.bitmap != bitmap) bitmap.dispose();
			currentTrackedAssets.set(key, existing);
			trackAsset(key);
			return existing;
		}
		if (bitmap == null)
		{
			var file:String = getPath(key, IMAGE, parentFolder, true);
			#if MODS_ALLOWED
			if (FileSystem.exists(file))
				bitmap = BitmapData.fromFile(file);
			else #end if (OpenFlAssets.exists(file, IMAGE))
				bitmap = OpenFlAssets.getBitmapData(file, false);

			if (bitmap == null)
			{
				trace('Bitmap not found: $file | key: $key');
				return null;
			}
		}

		if (allowGPU)
			MemoryManager.tryPushToGPU(key, bitmap);

		var graph:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, key);
		graph.persist = true;
		graph.destroyOnNoUse = false;

		currentTrackedAssets.set(key, graph);
		trackAsset(key);
		return graph;
	}

	inline static public function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
	{
		var path:String = getPath(key, TEXT, !ignoreMods);
		#if sys
		return (FileSystem.exists(path)) ? File.getContent(path) : null;
		#else
		return (OpenFlAssets.exists(path, TEXT)) ? Assets.getText(path) : null;
		#end
	}

	inline static public function font(key:String)
	{
		var folderKey:String = Language.getFileTranslation('fonts/$key');
		#if MODS_ALLOWED
		var file:String = modFolders(folderKey);
		if(FileSystem.exists(file)) return file;
		#end
		return 'assets/$folderKey';
	}

	public static function fileExists(key:String, type:AssetType, ?ignoreMods:Bool = false, ?parentFolder:String = null)
	{
		#if MODS_ALLOWED
		if(!ignoreMods)
		{
			var modKey:String = key;
			if(parentFolder == 'songs') modKey = 'songs/$key';

			for(mod in Mods.getGlobalMods())
				if (FileSystem.exists(mods('$mod/$modKey')))
					return true;

			if (FileSystem.exists(mods(Mods.currentModDirectory + '/' + modKey)) || FileSystem.exists(mods(modKey)))
				return true;
		}
		#end
		return (OpenFlAssets.exists(getPath(key, type, parentFolder, false)));
	}

	static public function getAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var useMod = false;
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if (imageLoaded == null) return null;
		var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
		if (cached != null) return cached;

		var myXml:Dynamic = getPath('images/$key.xml', TEXT, parentFolder, true);
		if(OpenFlAssets.exists(myXml) #if MODS_ALLOWED || (FileSystem.exists(myXml) && (useMod = true)) #end )
		{
			#if MODS_ALLOWED
			return parseSparrow(imageLoaded, (useMod ? File.getContent(myXml) : myXml));
			#else
			return parseSparrow(imageLoaded, myXml);
			#end
		}
		else
		{
			var myJson:Dynamic = getPath('images/$key.json', TEXT, parentFolder, true);
			if(OpenFlAssets.exists(myJson) #if MODS_ALLOWED || (FileSystem.exists(myJson) && (useMod = true)) #end )
			{
				#if MODS_ALLOWED
				return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (useMod ? File.getContent(myJson) : myJson));
				#else
				return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, myJson);
				#end
			}
		}
		return getPackerAtlas(key, parentFolder);
	}
	
	static public function getMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var parentFrames:FlxAtlasFrames = Paths.getAtlas(keys[0].trim(), parentFolder, allowGPU);
		if (parentFrames == null) return null;
		if(keys.length > 1)
		{
			var original:FlxAtlasFrames = parentFrames;
			parentFrames = new FlxAtlasFrames(parentFrames.parent);
			parentFrames.addAtlas(original, true);
			for (i in 1...keys.length)
			{
				var extraFrames:FlxAtlasFrames = Paths.getAtlas(keys[i].trim(), parentFolder, allowGPU);
				if(extraFrames != null)
					parentFrames.addAtlas(extraFrames, true);
			}
		}
		return parentFrames;
	}

	inline static public function getSparrowAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if (imageLoaded == null) return null;

		var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
		if (cached != null) return cached;

		#if MODS_ALLOWED
		var xml:String = modsXml(key);
		return parseSparrow(imageLoaded, FileSystem.exists(xml)
			? File.getContent(xml)
			: getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder));
		#else
		return parseSparrow(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder));
		#end
	}

	public static function parseSparrow(graphic:FlxGraphic, description:String):FlxAtlasFrames
	{
		if (graphic == null || description == null) return null;

		var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(graphic);
		if (cached != null) return cached;

		var xml:String = description;
		if (xml.indexOf('<') == -1)
		{
			if (OpenFlAssets.exists(xml, TEXT))
				xml = OpenFlAssets.getText(xml);
			#if sys
			else if (FileSystem.exists(xml))
				xml = File.getContent(xml);
			#end
			else
				return FlxAtlasFrames.fromSparrow(graphic, description);
		}

		var frames:FlxAtlasFrames = null;
		var len:Int = xml.length;
		var hasComments:Bool = xml.indexOf('<!--') != -1;
		var pos:Int = 0;

		while (pos < len)
		{
			var tagStart:Int = xml.indexOf('<SubTexture', pos);
			if (tagStart == -1) break;

			if (hasComments)
			{
				var cStart:Int = xml.indexOf('<!--', pos);
				if (cStart != -1 && cStart < tagStart)
				{
					var cEnd:Int = xml.indexOf('-->', cStart + 4);
					if (cEnd == -1) break;
					pos = cEnd + 3;
					continue;
				}
			}

			var afterName:Int = tagStart + 11;
			if (afterName >= len || xml.fastCodeAt(afterName) > 32)
			{
				pos = afterName;
				continue;
			}

			var tagEnd:Int = xml.indexOf('>', afterName);
			if (tagEnd == -1) break;

			var name:String = '';
			var x:Float = 0;
			var y:Float = 0;
			var w:Float = 0;
			var h:Float = 0;
			var fx:Float = 0;
			var fy:Float = 0;
			var fw:Float = 0;
			var fh:Float = 0;
			var trimmed:Bool = false;
			var rotated:Bool = false;
			var flipX:Bool = false;
			var flipY:Bool = false;

			var i:Int = afterName;
			while (i < tagEnd)
			{
				while (i < tagEnd && xml.fastCodeAt(i) <= 32) i++;
				if (i >= tagEnd || xml.fastCodeAt(i) == 47) break;

				var kStart:Int = i;
				while (i < tagEnd)
				{
					var c:Int = xml.fastCodeAt(i);
					if (c == 61 || c <= 32) break;
					i++;
				}
				var kEnd:Int = i;

				while (i < tagEnd && xml.fastCodeAt(i) != 61) i++;
				if (i >= tagEnd) break;
				i++;

				while (i < tagEnd && xml.fastCodeAt(i) <= 32) i++;
				if (i >= tagEnd) break;

				var quote:Int = xml.fastCodeAt(i);
				if (quote != 34 && quote != 39) break;
				i++;

				var vStart:Int = i;
				while (i < tagEnd && xml.fastCodeAt(i) != quote) i++;
				var vEnd:Int = i;
				if (i < tagEnd) i++;

				var val:String = xml.substring(vStart, vEnd);
				switch (xml.substring(kStart, kEnd))
				{
					case 'name':
						if (val.indexOf('&') != -1)
							val = val.replace('&amp;', '&').replace('&lt;', '<').replace('&gt;', '>').replace('&quot;', '"').replace('&apos;', "'");
						name = val;
					case 'x': x = Std.parseFloat(val);
					case 'y': y = Std.parseFloat(val);
					case 'width': w = Std.parseFloat(val);
					case 'height': h = Std.parseFloat(val);
					case 'frameX': fx = Std.parseFloat(val); trimmed = true;
					case 'frameY': fy = Std.parseFloat(val);
					case 'frameWidth': fw = Std.parseFloat(val);
					case 'frameHeight': fh = Std.parseFloat(val);
					case 'rotated': rotated = (val == 'true');
					case 'flipX': flipX = (val == 'true');
					case 'flipY': flipY = (val == 'true');
				}
			}

			if (frames == null) frames = new FlxAtlasFrames(graphic);
			var rect:FlxRect = FlxRect.get(x, y, w, h);
			var offset:FlxPoint = trimmed ? FlxPoint.get(-fx, -fy) : FlxPoint.get(0, 0);
			var sourceSize:FlxPoint = trimmed ? FlxPoint.get(fw, fh) : FlxPoint.get(w, h);
			if (rotated && !trimmed) sourceSize.set(sourceSize.y, sourceSize.x);
			frames.addAtlasFrame(rect, sourceSize, offset, name, rotated ? FlxFrameAngle.ANGLE_NEG_90 : FlxFrameAngle.ANGLE_0, flipX, flipY);

			pos = tagEnd + 1;
		}

		return frames != null ? frames : FlxAtlasFrames.fromSparrow(graphic, description);
	}

	inline static public function getPackerAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		var cached = FlxAtlasFrames.findFrame(imageLoaded); if (cached != null) return cached;
		#if MODS_ALLOWED
		var txtExists:Bool = false;
		
		var txt:String = modsTxt(key);
		if(FileSystem.exists(txt)) txtExists = true;

		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, (txtExists ? File.getContent(txt) : getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder)));
		#else
		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder));
		#end
	}

	inline static public function getAsepriteAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		var cached = FlxAtlasFrames.findFrame(imageLoaded); if (cached != null) return cached;
		#if MODS_ALLOWED
		var jsonExists:Bool = false;

		var json:String = modsImagesJson(key);
		if(FileSystem.exists(json)) jsonExists = true;

		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (jsonExists ? File.getContent(json) : getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder)));
		#else
		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder));
		#end
	}

	static public function formatToSongPath(path:String):String
	{
		var buf = new StringBuf();
		for (i in 0...path.length)
		{
			var c:Int = path.fastCodeAt(i);
			switch (c)
			{
				case 9, 10, 11, 12, 13, 32, 35, 38, 58, 59, 60, 62, 126:
					buf.addChar(45);
				case 33, 34, 37, 39, 44, 46, 63:
					continue;
				default:
					buf.addChar((c >= 65 && c <= 90) ? c + 32 : c);
			}
		}
		return buf.toString().trim();
	}

	public static var currentTrackedSounds:Map<String, Sound> = [];
	public static function returnSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true)
	{
		var file:String = getPath(Language.getFileTranslation(key) + '.$SOUND_EXT', SOUND, path, modsAllowed);

		//trace('precaching sound: $file');
		if(!currentTrackedSounds.exists(file))
		{
			#if sys
			if(FileSystem.exists(file))
				currentTrackedSounds.set(file, Sound.fromFile(file));
			#else
			if(OpenFlAssets.exists(file, SOUND))
				currentTrackedSounds.set(file, OpenFlAssets.getSound(file, false));
			#end
			else if(beepOnNull)
			{
				trace('SOUND NOT FOUND: $key, PATH: $path');
				FlxG.log.error('SOUND NOT FOUND: $key, PATH: $path');
				return FlxAssets.getSound('flixel/sounds/beep');
			}
		}
		trackAsset(file);
		return currentTrackedSounds.get(file);
	}

	#if MODS_ALLOWED
	inline static public function mods(key:String = '')
		return 'mods/' + key;

	inline static public function modsJson(key:String)
		return modFolders('data/' + key + '.json');

	inline static public function modsVideo(key:String)
		return modFolders('videos/' + key + '.' + VIDEO_EXT);

	inline static public function modsSounds(path:String, key:String)
		return modFolders(path + '/' + key + '.' + SOUND_EXT);

	inline static public function modsImages(key:String)
		return modFolders('images/' + key + '.png');

	inline static public function modsXml(key:String)
		return modFolders('images/' + key + '.xml');

	inline static public function modsTxt(key:String)
		return modFolders('images/' + key + '.txt');

	inline static public function modsImagesJson(key:String)
		return modFolders('images/' + key + '.json');

	static public function modFolders(key:String)
	{
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			var fileToCheck:String = mods(Mods.currentModDirectory + '/' + key);
			if(FileSystem.exists(fileToCheck))
				return fileToCheck;
		}

		for(mod in Mods.getGlobalMods())
		{
			var fileToCheck:String = mods(mod + '/' + key);
			if(FileSystem.exists(fileToCheck))
				return fileToCheck;
		}
		return 'mods/' + key;
	}
	#end

	#if flxanimate
	public static function loadAnimateAtlas(spr:FlxAnimate, folderOrImg:Dynamic, spriteJson:Dynamic = null, animationJson:Dynamic = null)
	{
		var changedAnimJson = false;
		var changedAtlasJson = false;
		var changedImage = false;
		
		if(spriteJson != null)
		{
			changedAtlasJson = true;
			spriteJson = File.getContent(spriteJson);
		}

		if(animationJson != null) 
		{
			changedAnimJson = true;
			animationJson = File.getContent(animationJson);
		}

		// is folder or image path
		if(Std.isOfType(folderOrImg, String))
		{
			var originalPath:String = folderOrImg;
			for (i in 0...10)
			{
				var st:String = '$i';
				if(i == 0) st = '';

				if(!changedAtlasJson)
				{
					spriteJson = getTextFromFile('images/$originalPath/spritemap$st.json');
					if(spriteJson != null)
					{
						//trace('found Sprite Json');
						changedImage = true;
						changedAtlasJson = true;
						folderOrImg = image('$originalPath/spritemap$st');
						break;
					}
				}
				else if(fileExists('images/$originalPath/spritemap$st.png', IMAGE))
				{
					//trace('found Sprite PNG');
					changedImage = true;
					folderOrImg = image('$originalPath/spritemap$st');
					break;
				}
			}

			if(!changedImage)
			{
				//trace('Changing folderOrImg to FlxGraphic');
				changedImage = true;
				folderOrImg = image(originalPath);
			}

			if(!changedAnimJson)
			{
				//trace('found Animation Json');
				changedAnimJson = true;
				animationJson = getTextFromFile('images/$originalPath/Animation.json');
			}
		}

		//trace(folderOrImg);
		//trace(spriteJson);
		//trace(animationJson);
		spr.loadAtlasEx(folderOrImg, spriteJson, animationJson);
	}
	#end
}
