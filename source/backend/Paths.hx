package backend;

import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;
import flixel.system.FlxAssets;

import openfl.display.BitmapData;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;

import lime.utils.Assets;
import flash.media.Sound;

import haxe.ds.ObjectMap;
import haxe.io.Path;
#if target.threaded
import sys.thread.Mutex;
#end

#if MODS_ALLOWED
import backend.Mods;
#end

@:access(openfl.display.BitmapData)
class Paths
{
	inline public static var SOUND_EXT = #if web "mp3" #else "ogg" #end;
	inline public static var VIDEO_EXT = "mp4";

	public static var dumpExclusions:Array<String> = ['assets/shared/music/freakyMenu.$SOUND_EXT'];
	public static var localTrackedAssets:Array<String> = [];
	static var _localTrackedSet:Map<String, Bool> = [];

	static var _songPathCache:Map<String, String> = new Map();
	static var _songPathCacheSize:Int = 0;

	#if target.threaded
	static var _songPathMutex:Mutex = new Mutex();
	static var _mainThread:sys.thread.Thread = sys.thread.Thread.current();
	#end

	#if MODS_ALLOWED
	static var _modFileIndex:Map<String, String> = new Map();
	static var _unindexedModRoots:Map<String, Bool> = new Map();
	static var _modIndexBuilt:Bool = false;
	static var _indexedModDir:String = null;
	static var _indexedGlobals:Array<String> = null;
	static var _cachedState:flixel.FlxState = null;
	static var _useModIndex:Bool = true;
	#if target.threaded
	static var _modIndexMutex:Mutex = new Mutex();
	#end
	#end

	public static function excludeAsset(key:String)
	{
		if (!dumpExclusions.contains(key))
			dumpExclusions.push(key);
	}

	static function rebuildLocalTrackedSet():Void
	{
		_localTrackedSet.clear();
		for (k in localTrackedAssets)
			if (k != null) _localTrackedSet.set(k, true);
	}

	public static inline function trackAsset(key:String):Void
	{
		if (key != null && !_localTrackedSet.exists(key))
		{
			_localTrackedSet.set(key, true);
			localTrackedAssets.push(key);
		}
	}

	public static function clearUnusedMemory()
	{
		rebuildLocalTrackedSet();
		var toRemove:Array<String> = [];
		for (key in currentTrackedAssets.keys())
		{
			if (!_localTrackedSet.exists(key) && !dumpExclusions.contains(key))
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

	@:access(flixel.system.frontEnds.BitmapFrontEnd._cache)
	public static function clearStoredMemory()
	{
		rebuildLocalTrackedSet();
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
			if (asset != null && !_localTrackedSet.exists(key) && !dumpExclusions.contains(key))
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
		var protectedGfx:ObjectMap<FlxGraphic, Bool> = new ObjectMap();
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
				var flxSpr:FlxSprite = cast spr;
				if (flxSpr.graphic != null) protectedGfx.set(flxSpr.graphic, true);
				if (flxSpr.frames != null && flxSpr.frames.parent != null) protectedGfx.set(flxSpr.frames.parent, true);
				#if flxanimate
				if (Std.isOfType(spr, objects.Character))
				{
					var ch:objects.Character = cast spr;
					if (ch.atlas != null) checkForGraphics(ch.atlas);
				}
				#end
			}
		}

		if (FlxG.state != null)
		{
			for (member in FlxG.state.members)
				checkForGraphics(member);

			var sub = FlxG.state.subState;
			while (sub != null)
			{
				for (member in sub.members)
					checkForGraphics(member);
				sub = sub.subState;
			}
		}

		var tiledGfx:FlxGraphic = objects.Note.getCachedTiledHoldGraphic();
		if (tiledGfx != null) protectedGfx.set(tiledGfx, true);

		if (states.PlayState.instance != null)
		{
			var ps = states.PlayState.instance;
			for (ch in ps.boyfriendMap) checkForGraphics(ch);
			for (ch in ps.dadMap) checkForGraphics(ch);
			for (ch in ps.gfMap) checkForGraphics(ch);
			for (ch in ps.extraCharacters) checkForGraphics(ch);
			if (ps.unspawnNotes != null)
				for (n in ps.unspawnNotes) checkForGraphics(n);
		}

		var toRemove:Array<String> = [];
		for (key in currentTrackedAssets.keys())
		{
			if (!dumpExclusions.contains(key) && key.indexOf('/achievements/') == -1)
			{
				var graphic:FlxGraphic = currentTrackedAssets.get(key);
				if (graphic == null || !protectedGfx.exists(graphic))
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

	#if MODS_ALLOWED
	public static function clearModCache():Void
	{
		#if target.threaded
		_modIndexMutex.acquire();
		#end
		_modIndexBuilt = false;
		_indexedModDir = null;
		_indexedGlobals = null;
		_cachedState = null;
		#if target.threaded
		_modIndexMutex.release();
		#end
	}

	static function normalizeModKey(key:String):String
	{
		if (key == null || key.length == 0) return '';
		var s:String = Path.normalize(key);
		while (s.length > 0 && s.fastCodeAt(0) == 47) s = s.substr(1);
		if (s == '.' || s == '..' || s.startsWith('../')) return null;
		#if windows
		return s.toLowerCase();
		#else
		return s;
		#end
	}

	static function indexModDirectory(target:Map<String, String>, absDir:String, relPrefix:String):Void
	{
		if (!FileSystem.exists(absDir) || !FileSystem.isDirectory(absDir)) return;
		var entries:Array<String> = null;
		try { entries = FileSystem.readDirectory(absDir); } catch (_:Dynamic) { return; }
		if (entries == null) return;

		for (entry in entries)
		{
			var full:String = absDir + '/' + entry;
			var rel:String = relPrefix.length > 0 ? (relPrefix + '/' + entry) : entry;
			var mapKey:String = #if windows rel.toLowerCase() #else rel #end;
			target.set(mapKey, full);
			if (FileSystem.isDirectory(full))
				indexModDirectory(target, full, rel);
		}
	}

	static function isSameModConfig(curDir:String, globals:Array<String>):Bool
	{
		if (curDir != _indexedModDir || _indexedGlobals == null || _indexedGlobals.length != globals.length)
			return false;
		for (i in 0...globals.length)
			if (globals[i] != _indexedGlobals[i])
				return false;
		return true;
	}

	static function getModIndexSnapshot():Map<String, String>
	{
		#if target.threaded
		_modIndexMutex.acquire();
		#end
		var result:Map<String, String> = null;
		try
		{
			#if target.threaded
			var isMain:Bool = (sys.thread.Thread.current() == _mainThread);
			#else
			var isMain:Bool = true;
			#end
			if (isMain && FlxG.state != _cachedState)
			{
				_cachedState = FlxG.state;
				if (_cachedState != null)
				{
					var clsName:String = Type.getClassName(Type.getClass(_cachedState));
					_useModIndex = (clsName == null || !clsName.startsWith('states.editors.'));
				}
				else _useModIndex = true;
			}

			if (_useModIndex)
			{
				var curDir:String = Mods.currentModDirectory;
				var globals:Array<String> = Mods.getGlobalMods();
				if (!_modIndexBuilt || !isSameModConfig(curDir, globals))
				{
					var newIndex:Map<String, String> = new Map();

					var unindexedRoots:Map<String, Bool> = new Map();
					if (FileSystem.exists('mods') && FileSystem.isDirectory('mods'))
					{
						var rootEntries:Array<String> = null;
						try { rootEntries = FileSystem.readDirectory('mods'); } catch (_:Dynamic) {}
						if (rootEntries != null)
						{
							for (entry in rootEntries)
							{
								var full:String = 'mods/' + entry;
								var mapKey:String = #if windows entry.toLowerCase() #else entry #end;
								if (!FileSystem.isDirectory(full))
									newIndex.set(mapKey, full);
								else if (Mods.ignoreModFolders == null || !Mods.ignoreModFolders.contains(entry))
									unindexedRoots.set(mapKey, true);
							}
						}
						if (Mods.ignoreModFolders != null)
						{
							for (folder in Mods.ignoreModFolders)
							{
								var abs:String = 'mods/' + folder;
								if (FileSystem.exists(abs) && FileSystem.isDirectory(abs))
								{
									newIndex.set(#if windows folder.toLowerCase() #else folder #end, abs);
									indexModDirectory(newIndex, abs, folder);
								}
							}
						}
					}

					var gi:Int = globals.length - 1;
					while (gi >= 0)
					{
						var gMod:String = globals[gi];
						if (gMod != null && gMod.length > 0 && gMod != curDir)
							indexModDirectory(newIndex, 'mods/' + gMod, '');
						gi--;
					}

					if (curDir != null && curDir.length > 0)
						indexModDirectory(newIndex, 'mods/' + curDir, '');

					_modFileIndex = newIndex;
					_indexedModDir = curDir;
					_indexedGlobals = globals.copy();
					_unindexedModRoots = unindexedRoots;
					_modIndexBuilt = true;
				}
				result = _modFileIndex;
			}
		}
		catch (e:Dynamic)
		{
			#if target.threaded
			_modIndexMutex.release();
			#end
			throw e;
		}
		#if target.threaded
		_modIndexMutex.release();
		#end
		return result;
	}

	static function resolveModFile(key:String):String
	{
		if (key == null || key.length == 0) return null;
		var norm:String = normalizeModKey(key);
		if (norm != null)
		{
			var indexRef = getModIndexSnapshot();
			if (indexRef != null)
			{
				var hit:String = indexRef.get(norm);
				if (hit != null) return hit;

				var slash:Int = norm.indexOf('/');
				var topDir:String = (slash > 0) ? norm.substr(0, slash) : norm;
				if (_unindexedModRoots.exists(topDir))
				{
					var loose:String = 'mods/' + key;
					if (FileSystem.exists(loose)) return loose;
				}
				return null;
			}
		}

		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			var fileToCheck:String = mods(Mods.currentModDirectory + '/' + key);
			if (FileSystem.exists(fileToCheck))
				return fileToCheck;
		}

		for (mod in Mods.getGlobalMods())
		{
			var fileToCheck:String = mods(mod + '/' + key);
			if (FileSystem.exists(fileToCheck))
				return fileToCheck;
		}

		var looseFallback:String = 'mods/' + key;
		return FileSystem.exists(looseFallback) ? looseFallback : null;
	}
	#end

	static public var currentLevel:String;
	static public function setCurrentLevel(name:String)
		currentLevel = name.toLowerCase();

	public static function getPath(file:String, ?type:AssetType = TEXT, ?parentfolder:String, ?modsAllowed:Bool = true):String
	{
		#if MODS_ALLOWED
		if (modsAllowed)
		{
			if (parentfolder != null)
			{
				var moddedWithParent:String = resolveModFile('$parentfolder/$file');
				if (moddedWithParent != null) return moddedWithParent;
				if (parentfolder != 'songs')
				{
					var moddedDirect:String = resolveModFile(file);
					if (moddedDirect != null) return moddedDirect;
				}
			}
			else
			{
				var modded:String = resolveModFile(file);
				if (modded != null) return modded;
			}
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
		var file:String = resolveModFile('videos/$key.$VIDEO_EXT');
		if (file != null) return file;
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
		if (postfix != null) songKey += '-' + postfix;
		return returnSound(songKey, 'songs', modsAllowed, false);
	}

	inline static public function soundRandom(key:String, min:Int, max:Int, ?modsAllowed:Bool = true)
		return sound(key + FlxG.random.int(min, max), modsAllowed);

	public static var currentTrackedAssets:Map<String, FlxGraphic> = [];
	static public function image(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxGraphic
	{
		var translated:String = Language.getFileTranslation('images/$key') + '.png';
		var file:String = getPath(translated, IMAGE, parentFolder, true);
		var cached:FlxGraphic = currentTrackedAssets.get(file);
		if (cached != null && !cached.isDestroyed && cached.bitmap != null)
		{
			if (allowGPU || cached.bitmap.readable)
			{
				trackAsset(file);
				return cached;
			}
			var cpuKey:String = file + ':cpu';
			var cpuCached:FlxGraphic = currentTrackedAssets.get(cpuKey);
			if (cpuCached != null && !cpuCached.isDestroyed && cpuCached.bitmap != null && cpuCached.bitmap.readable)
			{
				trackAsset(cpuKey);
				return cpuCached;
			}
		}
		return cacheBitmap(file, parentFolder, null, allowGPU, true);
	}

	public static function cacheBitmap(key:String, ?parentFolder:String = null, ?bitmap:BitmapData, ?allowGPU:Bool = true, ?isResolvedPath:Bool = false):FlxGraphic
	{
		var file:String = key;
		if (!isResolvedPath && bitmap == null)
		{
			var isDirectPath:Bool = (#if MODS_ALLOWED FileSystem.exists(key) || #end OpenFlAssets.exists(key, IMAGE));
			if (!isDirectPath)
				file = getPath(key, IMAGE, parentFolder, true);
		}

		var cacheKey:String = file;
		var existing:FlxGraphic = FlxG.bitmap.get(cacheKey);
		if (existing != null && !existing.isDestroyed && existing.bitmap != null)
		{
			if (allowGPU || existing.bitmap.readable)
			{
				if (bitmap != null && existing.bitmap != bitmap) bitmap.dispose();
				currentTrackedAssets.set(cacheKey, existing);
				trackAsset(cacheKey);
				return existing;
			}
			cacheKey = file + ':cpu';
			var cpuExisting:FlxGraphic = FlxG.bitmap.get(cacheKey);
			if (cpuExisting != null && !cpuExisting.isDestroyed && cpuExisting.bitmap != null && cpuExisting.bitmap.readable)
			{
				if (bitmap != null && cpuExisting.bitmap != bitmap) bitmap.dispose();
				currentTrackedAssets.set(cacheKey, cpuExisting);
				trackAsset(cacheKey);
				return cpuExisting;
			}
		}

		if (bitmap == null)
		{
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
			MemoryManager.tryPushToGPU(cacheKey, bitmap);

		var graph:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, cacheKey);
		graph.persist = true;
		graph.destroyOnNoUse = false;

		currentTrackedAssets.set(cacheKey, graph);
		trackAsset(cacheKey);
		return graph;
	}

	inline static public function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
	{
		var path:String = getPath(key, TEXT, null, !ignoreMods);
		#if sys
		return FileSystem.exists(path) ? File.getContent(path) : null;
		#else
		return OpenFlAssets.exists(path, TEXT) ? Assets.getText(path) : null;
		#end
	}

	inline static public function font(key:String)
	{
		var folderKey:String = Language.getFileTranslation('fonts/$key');
		#if MODS_ALLOWED
		var file:String = resolveModFile(folderKey);
		if (file != null) return file;
		#end
		return 'assets/$folderKey';
	}

	public static function fileExists(key:String, type:AssetType, ?ignoreMods:Bool = false, ?parentFolder:String = null)
	{
		#if MODS_ALLOWED
		if (!ignoreMods)
		{
			if (parentFolder != null)
			{
				if (resolveModFile('$parentFolder/$key') != null)
					return true;
				if (parentFolder != 'songs' && resolveModFile(key) != null)
					return true;
			}
			else if (resolveModFile(key) != null)
				return true;
		}
		#end
		return OpenFlAssets.exists(getPath(key, type, parentFolder, false));
	}

	static public function getAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if (imageLoaded == null) return null;
		var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
		if (cached != null) return cached;

		var translatedBase:String = Language.getFileTranslation('images/$key');
		var xmlPath:String = getPath('$translatedBase.xml', TEXT, parentFolder, true);
		#if MODS_ALLOWED
		if (FileSystem.exists(xmlPath))
			return parseSparrow(imageLoaded, File.getContent(xmlPath));
		#end
		if (OpenFlAssets.exists(xmlPath, TEXT))
			return parseSparrow(imageLoaded, xmlPath);

		var jsonPath:String = getPath('$translatedBase.json', TEXT, parentFolder, true);
		#if MODS_ALLOWED
		if (FileSystem.exists(jsonPath))
			return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, File.getContent(jsonPath));
		#end
		if (OpenFlAssets.exists(jsonPath, TEXT))
			return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, jsonPath);

		return getPackerAtlas(key, parentFolder, allowGPU);
	}

	static public function getMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var parentFrames:FlxAtlasFrames = Paths.getAtlas(keys[0].trim(), parentFolder, allowGPU);
		if (parentFrames == null) return null;
		if (keys.length > 1)
		{
			var original:FlxAtlasFrames = parentFrames;
			parentFrames = new FlxAtlasFrames(parentFrames.parent);
			parentFrames.addAtlas(original, true);
			for (i in 1...keys.length)
			{
				var extraFrames:FlxAtlasFrames = Paths.getAtlas(keys[i].trim(), parentFolder, allowGPU);
				if (extraFrames != null)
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

		var xmlPath:String = getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder, true);
		#if MODS_ALLOWED
		return parseSparrow(imageLoaded, FileSystem.exists(xmlPath) ? File.getContent(xmlPath) : xmlPath);
		#else
		return parseSparrow(imageLoaded, xmlPath);
		#end
	}

	static function decodeXmlEntities(val:String):String
	{
		if (val.indexOf('&') == -1) return val;
		var s:String = val;
		if (s.indexOf('&#') != -1)
		{
			var buf = new StringBuf();
			var i:Int = 0;
			var len:Int = s.length;
			while (i < len)
			{
				if (s.fastCodeAt(i) == 38 && i + 2 < len && s.fastCodeAt(i + 1) == 35)
				{
					var semi:Int = s.indexOf(';', i + 2);
					if (semi != -1 && semi - i <= 10)
					{
						var codeStr:String = s.substring(i + 2, semi);
						var code:Null<Int> = (codeStr.length > 1 && (codeStr.fastCodeAt(0) == 120 || codeStr.fastCodeAt(0) == 88))
							? Std.parseInt('0x' + codeStr.substr(1))
							: Std.parseInt(codeStr);
						if (code != null && code > 0)
						{
							buf.addChar(code);
							i = semi + 1;
							continue;
						}
					}
				}
				buf.addChar(s.fastCodeAt(i));
				i++;
			}
			s = buf.toString();
		}
		if (s.indexOf('&') != -1)
			s = s.replace('&lt;', '<').replace('&gt;', '>').replace('&quot;', '"').replace('&apos;', "'").replace('&amp;', '&');
		return s;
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
			var hasFrameX:Bool = false;
			var hasFrameY:Bool = false;
			var hasFrameW:Bool = false;
			var hasFrameH:Bool = false;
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
					case 'name': name = decodeXmlEntities(val);
					case 'x': x = Std.parseFloat(val);
					case 'y': y = Std.parseFloat(val);
					case 'width': w = Std.parseFloat(val);
					case 'height': h = Std.parseFloat(val);
					case 'frameX': fx = Std.parseFloat(val); hasFrameX = true;
					case 'frameY': fy = Std.parseFloat(val); hasFrameY = true;
					case 'frameWidth': fw = Std.parseFloat(val); hasFrameW = true;
					case 'frameHeight': fh = Std.parseFloat(val); hasFrameH = true;
					case 'rotated': rotated = (val == 'true');
					case 'flipX': flipX = (val == 'true');
					case 'flipY': flipY = (val == 'true');
				}
			}

			if (frames == null) frames = new FlxAtlasFrames(graphic);
			var trimmed:Bool = hasFrameX || hasFrameY || hasFrameW || hasFrameH;
			var rect:FlxRect = FlxRect.get(x, y, w, h);
			var offset:FlxPoint = trimmed ? FlxPoint.get(-fx, -fy) : FlxPoint.get(0, 0);
			var baseW:Float = rotated ? h : w;
			var baseH:Float = rotated ? w : h;
			var sourceSize:FlxPoint = trimmed
				? FlxPoint.get(hasFrameW ? fw : baseW, hasFrameH ? fh : baseH)
				: FlxPoint.get(baseW, baseH);
			frames.addAtlasFrame(rect, sourceSize, offset, name, rotated ? FlxFrameAngle.ANGLE_NEG_90 : FlxFrameAngle.ANGLE_0, flipX, flipY);

			pos = tagEnd + 1;
		}

		return frames != null ? frames : FlxAtlasFrames.fromSparrow(graphic, description);
	}

	inline static public function getPackerAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if (imageLoaded == null) return null;
		var cached = FlxAtlasFrames.findFrame(imageLoaded);
		if (cached != null) return cached;

		var txtPath:String = getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder, true);
		#if MODS_ALLOWED
		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, FileSystem.exists(txtPath) ? File.getContent(txtPath) : txtPath);
		#else
		return FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, txtPath);
		#end
	}

	inline static public function getAsepriteAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if (imageLoaded == null) return null;
		var cached = FlxAtlasFrames.findFrame(imageLoaded);
		if (cached != null) return cached;

		var jsonPath:String = getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder, true);
		#if MODS_ALLOWED
		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, FileSystem.exists(jsonPath) ? File.getContent(jsonPath) : jsonPath);
		#else
		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, jsonPath);
		#end
	}

	static public function formatToSongPath(path:String):String
	{
		if (path == null) return '';
		#if target.threaded _songPathMutex.acquire(); #end
		var cached:String = _songPathCache.get(path);
		#if target.threaded _songPathMutex.release(); #end
		if (cached != null) return cached;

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
		var res:String = buf.toString().trim();

		#if target.threaded _songPathMutex.acquire(); #end
		if (_songPathCacheSize > 512)
		{
			_songPathCache.clear();
			_songPathCacheSize = 0;
		}
		if (!_songPathCache.exists(path))
		{
			_songPathCache.set(path, res);
			_songPathCacheSize++;
		}
		#if target.threaded _songPathMutex.release(); #end
		return res;
	}

	public static var currentTrackedSounds:Map<String, Sound> = [];
	public static function returnSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true)
	{
		var file:String = getPath(Language.getFileTranslation(key) + '.$SOUND_EXT', SOUND, path, modsAllowed);

		var cached:Sound = currentTrackedSounds.get(file);
		if (cached != null)
		{
			trackAsset(file);
			return cached;
		}

		#if sys
		if (FileSystem.exists(file))
		{
			cached = Sound.fromFile(file);
			currentTrackedSounds.set(file, cached);
		}
		#else
		if (OpenFlAssets.exists(file, SOUND))
		{
			cached = OpenFlAssets.getSound(file, false);
			currentTrackedSounds.set(file, cached);
		}
		#end
		else if (beepOnNull)
		{
			trace('SOUND NOT FOUND: $key, PATH: $path');
			FlxG.log.error('SOUND NOT FOUND: $key, PATH: $path');
			return FlxAssets.getSound('flixel/sounds/beep');
		}

		trackAsset(file);
		return cached;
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

	static public function modFolders(key:String):String
	{
		var found:String = resolveModFile(key);
		return found != null ? found : ('mods/' + key);
	}
	#end

	#if flxanimate
	public static function loadAnimateAtlas(spr:FlxAnimate, folderOrImg:Dynamic, spriteJson:Dynamic = null, animationJson:Dynamic = null)
	{
		var changedAnimJson = false;
		var changedAtlasJson = false;
		var changedImage = false;

		if (spriteJson != null)
		{
			changedAtlasJson = true;
			spriteJson = File.getContent(spriteJson);
		}

		if (animationJson != null)
		{
			changedAnimJson = true;
			animationJson = File.getContent(animationJson);
		}

		if (Std.isOfType(folderOrImg, String))
		{
			var originalPath:String = folderOrImg;
			for (i in 0...10)
			{
				var st:String = (i == 0) ? '' : '$i';

				if (!changedAtlasJson)
				{
					spriteJson = getTextFromFile('images/$originalPath/spritemap$st.json');
					if (spriteJson != null)
					{
						changedImage = true;
						changedAtlasJson = true;
						folderOrImg = image('$originalPath/spritemap$st');
						break;
					}
				}
				else if (fileExists('images/$originalPath/spritemap$st.png', IMAGE))
				{
					changedImage = true;
					folderOrImg = image('$originalPath/spritemap$st');
					break;
				}
			}

			if (!changedImage)
			{
				changedImage = true;
				folderOrImg = image(originalPath);
			}

			if (!changedAnimJson)
			{
				changedAnimJson = true;
				animationJson = getTextFromFile('images/$originalPath/Animation.json');
			}
		}

		spr.loadAtlasEx(folderOrImg, spriteJson, animationJson);
	}
	#end
}