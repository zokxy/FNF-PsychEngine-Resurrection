package objects;

import backend.animation.PsychAnimationController;
import objects.Note.NoteSplashData;
import shaders.RGBPalette;
import flixel.system.FlxAssets.FlxShader;

typedef RGB = {
	r:Null<Int>,
	g:Null<Int>,
	b:Null<Int>
}

typedef NoteSplashAnim = {
	name:String,
	noteData:Int,
	prefix:String,
	indices:Array<Int>,
	offsets:Array<Float>,
	fps:Array<Int>
}

typedef NoteSplashConfig = {
	animations:Map<String, NoteSplashAnim>,
	scale:Float,
	allowRGB:Bool,
	allowPixel:Bool,
	rgb:Array<Null<RGB>>
}

typedef SplashShaderEntry = {
	r:Int,
	g:Int,
	b:Int,
	mult:Float,
	px:Float,
	shader:PixelSplashShader
}

class NoteSplash extends FlxSprite
{
	public var rgbShader:PixelSplashShaderRef;
	public var texture:String;
	var _requestedTexture:String = null;
	public var config(default, set):NoteSplashConfig;
	public var babyArrow:StrumNote;
	public var lineScale:Float = 1;
	public var noteData:Int = 0;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var inEditor:Bool = false;

	var spawned:Bool = false;
	var noteDataMap:Map<Int, String> = new Map();

	public static var defaultNoteSplash(default, never):String = "noteSplashes/noteSplashes";
	public static var configs:Map<String, NoteSplashConfig> = new Map();

	static var _cachedSplashSkinPref:String = null;
	static var _cachedSplashSkinPostfix:String = '';
	static var _cachedDefaultTexture:String = "noteSplashes/noteSplashes";

	public function new(?x:Float = 0, ?y:Float = 0, ?splash:String)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		rgbShader = new PixelSplashShaderRef(this);
		shader = rgbShader.shader;

		loadSplash(splash);
		animation.finishCallback = onAnimFinish;
	}

	function onAnimFinish(name:String):Void
	{
		kill();
		spawned = false;
	}

	public var maxAnims(default, set):Int = 0;
	public function loadSplash(?splash:String)
	{
		config = null;
		maxAnims = 0;

		if (splash == null)
		{
			splash = getDefaultSplashTexture();
			if (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0)
				splash = PlayState.SONG.splashSkin;
		}

		_requestedTexture = splash;
		texture = splash;
		frames = Paths.getSparrowAtlas(texture);
		if (frames == null)
		{
			texture = getDefaultSplashTexture();
			frames = Paths.getSparrowAtlas(texture);
			if (frames == null)
			{
				texture = defaultNoteSplash;
				frames = Paths.getSparrowAtlas(texture);
			}
		}

		var path:String = 'images/$texture';
		var configKey:String = (frames != null && frames.parent != null && frames.parent.key != null) ? frames.parent.key : path;
		if (configs.exists(configKey))
		{
			this.config = configs.get(configKey);
			for (anim in this.config.animations)
			{
				if (anim.noteData % 4 == 0)
					maxAnims++;
			}
			return;
		}
		else if (Paths.fileExists('$path.json', TEXT))
		{
			var parsed:Dynamic = null;
			try { parsed = haxe.Json.parse(Paths.getTextFromFile('$path.json')); } catch (_:Dynamic) {}
			if (parsed != null)
			{
				var tempConfig:NoteSplashConfig = {
					animations: new Map(),
					scale: (parsed.scale != null && !Math.isNaN(parsed.scale) && parsed.scale > 0) ? parsed.scale : 1.0,
					allowRGB: parsed.allowRGB != null ? (parsed.allowRGB == true) : true,
					allowPixel: parsed.allowPixel != null ? (parsed.allowPixel == true) : true,
					rgb: parsed.rgb
				}

				if (parsed.animations != null)
				{
					for (i in Reflect.fields(parsed.animations))
					{
						var anim:NoteSplashAnim = Reflect.field(parsed.animations, i);
						if (anim == null) continue;
						if (anim.fps == null || anim.fps.length < 2) anim.fps = [22, 26];
						tempConfig.animations.set(i, anim);
						if (anim.noteData % 4 == 0)
							maxAnims++;
					}
				}

				this.config = tempConfig;
				configs.set(configKey, this.config);
				return;
			}
		}

		var tempConfig:NoteSplashConfig = createConfig();
		var anim:String = 'note splash';
		var fps:Array<Null<Int>> = [22, 26];
		var offsets:Array<Array<Float>> = [[0, 0]];
		if (Paths.fileExists('$path.txt', TEXT))
		{
			var configFile:Array<String> = CoolUtil.listFromString(Paths.getTextFromFile('$path.txt'));
			if (configFile.length > 0)
			{
				anim = configFile[0];
				if (configFile.length > 1)
				{
					var framerates:Array<String> = configFile[1].split(' ');
					fps = [Std.parseInt(framerates[0]), Std.parseInt(framerates[1])];
					if (fps[0] == null) fps[0] = 22;
					if (fps[1] == null) fps[1] = 26;

					if (configFile.length > 2)
					{
						offsets = [];
						for (i in 2...configFile.length)
						{
							if (configFile[i].trim() != '')
							{
								var animOffs:Array<String> = configFile[i].split(' ');
								var ox:Float = Std.parseFloat(animOffs[0]);
								var oy:Float = Std.parseFloat(animOffs[1]);
								if (Math.isNaN(ox)) ox = 0;
								if (Math.isNaN(oy)) oy = 0;
								offsets.push([ox, oy]);
							}
						}
					}
				}
			}
		}

		var failedToFind:Bool = false;
		while (true)
		{
			for (v in Note.colArray)
			{
				if (!checkForAnim('$anim $v ${maxAnims + 1}'))
				{
					failedToFind = true;
					break;
				}
			}
			if (failedToFind) break;
			maxAnims++;
		}

		for (animNum in 0...maxAnims)
		{
			for (i => col in Note.colArray)
			{
				var data:Int = i % Note.colArray.length + (animNum * Note.colArray.length);
				var name:String = animNum > 0 ? '$col' + (animNum + 1) : col;
				var offset:Array<Float> = offsets[FlxMath.wrap(data, 0, Std.int(offsets.length - 1))];
				addAnimationToConfig(tempConfig, 1, name, '$anim $col ${animNum + 1}', fps, offset, [], data);
			}
		}

		this.config = tempConfig;
		configs.set(configKey, this.config);
	}

	public function spawnSplashNote(?x:Float = 0, ?y:Float = 0, ?noteData:Int = 0, ?note:Note, ?randomize:Bool = true)
	{
		var splashData:NoteSplashData = (note != null && note.hasCustomSplashData()) ? note.noteSplashData : null;
		if (splashData != null && splashData.disabled)
		{
			if (!inEditor)
			{
				kill();
				spawned = false;
			}
			return;
		}

		var targetAlpha:Float = (splashData != null) ? splashData.a : ClientPrefs.data.splashAlpha;
		if (!inEditor && targetAlpha <= 0)
		{
			kill();
			spawned = false;
			return;
		}

		aliveTime = 0;

		if (!inEditor)
		{
			var loadedTexture:String = getDefaultSplashTexture();
			if (splashData != null && splashData.texture != null && splashData.texture.length > 0)
				loadedTexture = splashData.texture;
			else if (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0)
				loadedTexture = PlayState.SONG.splashSkin;

			if (_requestedTexture != loadedTexture && texture != loadedTexture) loadSplash(loadedTexture);
		}

		if (babyArrow != null)
			setPosition(babyArrow.x - Note.swagWidth * 0.95 * lineScale, babyArrow.y - Note.swagWidth * lineScale);
		else
			setPosition(x, y);

		if (note != null)
			noteData = note.noteData;

		var colCount:Int = Note.colArray.length;
		var safeCol:Int = ((noteData % colCount) + colCount) % colCount;
		if (randomize && maxAnims > 1)
			noteData = safeCol + (FlxG.random.int(0, maxAnims - 1) * colCount);

		this.noteData = noteData;
		var anim:String = playDefaultAnim();

		var useRGBShader:Bool = false;
		var sr:FlxColor = 0xFFFF0000;
		var sg:FlxColor = 0xFF00FF00;
		var sb:FlxColor = 0xFF0000FF;
		var sm:Float = 1.0;

		if (config.allowRGB)
		{
			var colIdx:Int = safeCol;
			var globalPal:RGBPalette = Note.initializeGlobalRGBShader(colIdx);
			var allowNoteRGB:Bool = (splashData == null) ? true : splashData.useRGBShader;
			if (inEditor || (allowNoteRGB && (PlayState.SONG == null || !PlayState.SONG.disableNoteRGB)))
			{
				useRGBShader = true;
				sr = globalPal.r;
				sg = globalPal.g;
				sb = globalPal.b;
				sm = globalPal.mult;

				var useGlobal:Bool = (splashData != null && splashData.useGlobalShader);
				if (!useGlobal || inEditor)
				{
					var colors = config.rgb;
					if (colors != null)
					{
						var rgbList:Array<Array<FlxColor>> = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
						var arr:Array<FlxColor> = (rgbList != null && rgbList.length > 0) ? rgbList[colIdx % rgbList.length] : null;
						sr = 0xFFFF0000;
						sg = 0xFF00FF00;
						sb = 0xFF0000FF;
						sm = 1.0;

						for (i in 0...colors.length)
						{
							if (i > 2) break;

							var fallback:FlxColor = (arr != null && i < arr.length) ? arr[i] : (i == 0 ? 0xFFFF0000 : (i == 1 ? 0xFF00FF00 : 0xFF0000FF));
							var rgb = colors[i];
							if (rgb == null)
							{
								if (i == 0) sr = fallback;
								else if (i == 1) sg = fallback;
								else if (i == 2) sb = fallback;
								continue;
							}

							var r:Null<Int> = rgb.r;
							var g:Null<Int> = rgb.g;
							var b:Null<Int> = rgb.b;
							if (r == null || Math.isNaN(r) || r < 0) r = fallback.red;
							if (g == null || Math.isNaN(g) || g < 0) g = fallback.green;
							if (b == null || Math.isNaN(b) || b < 0) b = fallback.blue;

							var color:FlxColor = FlxColor.fromRGB(r, g, b);
							if (i == 0) sr = color;
							else if (i == 1) sg = color;
							else if (i == 2) sb = color;
						}
					}

					if (splashData != null)
					{
						if (splashData.r != -1) sr = splashData.r;
						if (splashData.g != -1) sg = splashData.g;
						if (splashData.b != -1) sb = splashData.b;
					}
				}
			}
		}

		rgbShader.pixelAmount = !config.allowPixel ? 1 : (PlayState.isPixelStage ? PlayState.daPixelZoom : 1);
		if (useRGBShader)
			rgbShader.setRGBValues(sr, sg, sb, sm, rgbShader.pixelAmount);
		else
			rgbShader.reset();
		rgbShader.enabled = useRGBShader;

		offset.set(10, 10);
		var conf:NoteSplashAnim = config.animations.get(anim);
		if (conf != null && conf.offsets != null)
		{
			offset.x += conf.offsets[0];
			offset.y += conf.offsets[1];
		}
		centerOrigin();
		scale.set(config.scale * lineScale, config.scale * lineScale);
		if (lineScale != 1)
		{
			offset.set(
				offset.x * lineScale + origin.x * (1 - lineScale),
				offset.y * lineScale + origin.y * (1 - lineScale)
			);
		}

		alpha = (splashData != null) ? splashData.a : ClientPrefs.data.splashAlpha;

		if (splashData != null) antialiasing = splashData.antialiasing;
		else antialiasing = ClientPrefs.data.antialiasing && !PlayState.isPixelStage;
		if (PlayState.isPixelStage && config.allowPixel) antialiasing = false;

		var minFps:Int = 22;
		var maxFps:Int = 26;
		if (conf != null && conf.fps != null && conf.fps.length > 0)
		{
			minFps = conf.fps[0];
			if (minFps < 0) minFps = 0;

			maxFps = conf.fps.length > 1 ? conf.fps[1] : minFps;
			if (maxFps < 0) maxFps = 0;
		}

		if (animation.curAnim != null)
			animation.curAnim.frameRate = FlxG.random.int(minFps, maxFps);

		spawned = true;
	}

	public function playDefaultAnim()
	{
		var anim:String = noteDataMap.get(noteData);
		if (anim != null && animation.exists(anim))
			animation.play(anim, true);

		return anim;
	}

	function checkForAnim(anim:String)
	{
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, anim);

		return animFrames.length > 0;
	}

	var aliveTime:Float = 0;
	static var buggedKillTime:Float = 0.5;
	override function update(elapsed:Float)
	{
		if (spawned)
		{
			aliveTime += elapsed;
			if (animation.curAnim == null && aliveTime >= buggedKillTime)
			{
				kill();
				spawned = false;
			}
		}

		if (babyArrow != null)
		{
			if (copyX)
				x = babyArrow.x - Note.swagWidth * 0.95 * lineScale;

			if (copyY)
				y = babyArrow.y - Note.swagWidth * lineScale;
		}
		super.update(elapsed);
	}

	static inline function refreshSplashSkinCache():Void
	{
		var pref:String = ClientPrefs.data.splashSkin;
		if (pref != _cachedSplashSkinPref)
		{
			_cachedSplashSkinPref = pref;
			if (pref != null && pref != ClientPrefs.defaultData.splashSkin)
				_cachedSplashSkinPostfix = '-' + pref.trim().toLowerCase().replace(' ', '-');
			else
				_cachedSplashSkinPostfix = '';
			_cachedDefaultTexture = defaultNoteSplash + _cachedSplashSkinPostfix;
		}
	}

	public static function getSplashSkinPostfix():String
	{
		refreshSplashSkinCache();
		return _cachedSplashSkinPostfix;
	}

	public static inline function getDefaultSplashTexture():String
	{
		refreshSplashSkinCache();
		return _cachedDefaultTexture;
	}

	public static function createConfig():NoteSplashConfig
	{
		return {
			animations: new Map(),
			scale: 1,
			allowRGB: true,
			allowPixel: true,
			rgb: null
		}
	}

	public static function addAnimationToConfig(config:NoteSplashConfig, scale:Float, name:String, prefix:String, fps:Array<Int>, offsets:Array<Float>, indices:Array<Int>, noteData:Int):NoteSplashConfig
	{
		if (config == null) config = createConfig();

		config.animations.set(name, {name: name, noteData: noteData, prefix: prefix, indices: indices, offsets: offsets, fps: fps});
		config.scale = scale;
		return config;
	}

	function set_config(value:NoteSplashConfig):NoteSplashConfig
	{
		if (value == null) value = createConfig();

		@:privateAccess
		animation.clearAnimations();
		noteDataMap.clear();

		for (i in value.animations)
		{
			var key:String = i.name;
			if (i.prefix.length > 0 && key != null && key.length > 0)
			{
				if (i.indices != null && i.indices.length > 0)
					animation.addByIndices(key, i.prefix, i.indices, "", (i.fps != null && i.fps.length > 1 ? i.fps[1] : 24), false);
				else
					animation.addByPrefix(key, i.prefix, (i.fps != null && i.fps.length > 1 ? i.fps[1] : 24), false);

				noteDataMap.set(i.noteData, key);
			}
		}

		scale.set(value.scale, value.scale);
		return config = value;
	}

	function set_maxAnims(value:Int)
	{
		if(value>0)
			noteData=Std.int(FlxMath.wrap(noteData,0,(value*Note.colArray.length)-1));
		else
			noteData=0;

		return maxAnims=value;
	}

	override public function destroy()
	{
		babyArrow=null;
		if(noteDataMap!=null) noteDataMap.clear();
		if(rgbShader!=null) rgbShader.reset();
		rgbShader=null;
		super.destroy();
	}
}
class PixelSplashShaderRef
{
	static inline var MAX_CACHED_SHADERS:Int = 32;
	public static var shaderCache:Map<String, PixelSplashShader> = new Map();
	static var _fastCache:Array<SplashShaderEntry> = [];
	static var _firstKey:String = null;
	static var _cacheCount:Int = 0;

	public static function clearCache():Void
	{
		shaderCache.clear();
		_fastCache.resize(0);
		_firstKey = null;
		_cacheCount = 0;
	}

	static inline function syncExternalClear():Void
	{
		if (_firstKey != null && !shaderCache.exists(_firstKey))
		{
			_fastCache.resize(0);
			_firstKey = null;
			_cacheCount = 0;
		}
	}

	public var shader:PixelSplashShader;
	public var pixelAmount:Float = 1;
	public var enabled(default, set):Bool = true;
	var _owner:NoteSplash;
	var _dynamicShader:PixelSplashShader = null;
	var _lastR:FlxColor = -1;
	var _lastG:FlxColor = -1;
	var _lastB:FlxColor = -1;
	var _lastMult:Float = -1;
	var _lastPx:Float = -1;

	inline function applyShader(s:PixelSplashShader):Void
	{
		shader = s;
		if (_owner != null)
			_owner.shader = enabled ? s : null;
	}

	public function copyValues(tempShader:RGBPalette)
	{
		if (tempShader == null)
		{
			_lastR = -1;
			applyShader(null);
			return;
		}

		syncExternalClear();

		var r0 = tempShader.shader.r.value[0];
		var r1 = tempShader.shader.r.value[1];
		var r2 = tempShader.shader.r.value[2];
		var g0 = tempShader.shader.g.value[0];
		var g1 = tempShader.shader.g.value[1];
		var g2 = tempShader.shader.g.value[2];
		var b0 = tempShader.shader.b.value[0];
		var b1 = tempShader.shader.b.value[1];
		var b2 = tempShader.shader.b.value[2];
		var m = tempShader.shader.mult.value[0];

		var key:String = '$r0,$r1,$r2|$g0,$g1,$g2|$b0,$b1,$b2|$m|$pixelAmount';

		var cached = shaderCache.get(key);
		if (cached == null)
		{
			if (_cacheCount >= MAX_CACHED_SHADERS)
			{
				if (_dynamicShader == null)
					_dynamicShader = new PixelSplashShader();
				_dynamicShader.r.value = [r0, r1, r2];
				_dynamicShader.g.value = [g0, g1, g2];
				_dynamicShader.b.value = [b0, b1, b2];
				_dynamicShader.mult.value = [m];
				_dynamicShader.uBlocksize.value = [pixelAmount, pixelAmount];
				_lastR = -1;
				applyShader(_dynamicShader);
				return;
			}

			cached = new PixelSplashShader();
			cached.r.value = [r0, r1, r2];
			cached.g.value = [g0, g1, g2];
			cached.b.value = [b0, b1, b2];
			cached.mult.value = [m];
			cached.uBlocksize.value = [pixelAmount, pixelAmount];
			shaderCache.set(key, cached);
			if (_firstKey == null) _firstKey = key;
			_cacheCount++;
		}

		_lastR = -1;
		applyShader(cached);
	}

	public function setRGBValues(r:FlxColor, g:FlxColor, b:FlxColor, mult:Float, pixelAmount:Float = 1)
	{
		if (shader != null && _lastR == r && _lastG == g && _lastB == b && _lastMult == mult && _lastPx == pixelAmount)
		{
			if (_owner != null)
				_owner.shader = enabled ? shader : null;
			return;
		}
		_lastR = r;
		_lastG = g;
		_lastB = b;
		_lastMult = mult;
		_lastPx = pixelAmount;

		syncExternalClear();

		var ri:Int = r;
		var gi:Int = g;
		var bi:Int = b;
		for (i in 0..._fastCache.length)
		{
			var e = _fastCache[i];
			if (e.r == ri && e.g == gi && e.b == bi && e.mult == mult && e.px == pixelAmount)
			{
				applyShader(e.shader);
				return;
			}
		}

		var key:String = '$ri|$gi|$bi|$mult|$pixelAmount';
		var cached = shaderCache.get(key);
		if (cached == null)
		{
			if (_cacheCount >= MAX_CACHED_SHADERS)
			{
				if (_dynamicShader == null)
					_dynamicShader = new PixelSplashShader();
				_dynamicShader.r.value = [r.redFloat, r.greenFloat, r.blueFloat];
				_dynamicShader.g.value = [g.redFloat, g.greenFloat, g.blueFloat];
				_dynamicShader.b.value = [b.redFloat, b.greenFloat, b.blueFloat];
				_dynamicShader.mult.value = [mult];
				_dynamicShader.uBlocksize.value = [pixelAmount, pixelAmount];
				applyShader(_dynamicShader);
				return;
			}

			cached = new PixelSplashShader();
			cached.r.value = [r.redFloat, r.greenFloat, r.blueFloat];
			cached.g.value = [g.redFloat, g.greenFloat, g.blueFloat];
			cached.b.value = [b.redFloat, b.greenFloat, b.blueFloat];
			cached.mult.value = [mult];
			cached.uBlocksize.value = [pixelAmount, pixelAmount];
			shaderCache.set(key, cached);
			_cacheCount++;
		}
		if (_firstKey == null) _firstKey = key;
		_fastCache.push({r: ri, g: gi, b: bi, mult: mult, px: pixelAmount, shader: cached});
		applyShader(cached);
	}

	function set_enabled(value:Bool):Bool
	{
		enabled = value;
		if (_owner != null)
			_owner.shader = enabled ? shader : null;
		return value;
	}

	

	public function reset():Void
	{
		shader = null;
		_lastR = -1;
		if (_owner != null)
			_owner.shader = null;
	}

	public function new(?owner:NoteSplash)
	{
		_owner = owner;
		shader = null;
	}
}

class PixelSplashShader extends FlxShader
{
	@:glFragmentHeader('
		#pragma header

		uniform vec3 r;
		uniform vec3 g;
		uniform vec3 b;
		uniform float mult;
		uniform vec2 uBlocksize;

		vec4 flixel_texture2DCustom(sampler2D bitmap, vec2 coord) {
			vec2 blocks = openfl_TextureSize / uBlocksize;
			vec4 color = flixel_texture2D(bitmap, floor(coord * blocks) / blocks);
			if (!hasTransform) {
				return color;
			}

			if (color.a == 0.0 || mult == 0.0) {
				return color * openfl_Alphav;
			}

			vec4 newColor = color;
			newColor.rgb = min(color.r * r + color.g * g + color.b * b, vec3(1.0));
			newColor.a = color.a;

			color = mix(color, newColor, mult);

			if (color.a > 0.0) {
				return vec4(color.rgb, color.a);
			}
			return vec4(0.0, 0.0, 0.0, 0.0);
		}')

	@:glFragmentSource('
		#pragma header

		void main() {
			gl_FragColor = flixel_texture2DCustom(bitmap, openfl_TextureCoordv);
		}')

	public function new()
	{
		super();
	}
}