package debug;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.util.FlxStringUtil;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import openfl.ui.Keyboard;
import openfl.utils.Assets;

class FPSCounter extends Sprite
{
	public var currentFPS(default, null):Int = 0;
	public var memoryMegas(get, never):Float;
	public var processMemory(get, never):Float;
	public var updateInterval:Float = 250.0;
	public var extended:Bool = false;

	@:noCompletion var times:Array<Float> = [for (_ in 0...512) 0.0];
	var _timesHead:Int = 0;
	var _timesCount:Int = 0;
	var deltaTimeout:Float = 0.0;
	var frameMs:Float = 0.0;

	var label:TextField;
	var fpsFmt:TextFormat;
	var subFmt:TextFormat;
	var baseColor:Int;
	var lastColor:Int = -1;
	var lastLineLen:Int = 0;
	var lastBgW:Float = -1;
	var lastBgH:Float = -1;

	var _lastFPS:Int = -1;
	var _lastFrameMs10:Int = -1;
	var _lastMemBytes:Float = -1;
	var _lastProcMemBytes:Float = -1;
	var _lastVramBytes:Float = -1;
	var _lastGlVramBytes:Float = -1;
	var _lastExtended:Bool = false;
	var _lastShowVRAM:Bool = false;
	var _lastStateRef:FlxState = null;
	var _lastSubStateRef:FlxSubState = null;
	var _cachedStateName:String = '';
	var _cachedSubStateName:String = '';

	public function new(x:Float = 10, y:Float = 10, color:Int = 0xFFFFFF)
	{
		super();

		this.x = x;
		this.y = y;
		this.baseColor = (color == 0x000000) ? 0xFFFFFF : color;

		mouseEnabled = false;
		mouseChildren = false;

		var font = Assets.exists("assets/shared/fonts/vcr.ttf", FONT) ? Assets.getFont("assets/shared/fonts/vcr.ttf") : null;
		var fontName = font != null ? font.fontName : "_sans";

		fpsFmt = new TextFormat(fontName, 13, baseColor);
		subFmt = new TextFormat(fontName, 11, 0xCCCCCC);

		label = new TextField();
		label.x = 5;
		label.y = 3;
		label.selectable = false;
		label.mouseEnabled = false;
		label.wordWrap = false;
		label.multiline = true;
		label.autoSize = TextFieldAutoSize.LEFT;
		label.embedFonts = font != null;
		label.defaultTextFormat = subFmt;
		addChild(label);

		addEventListener(Event.ADDED_TO_STAGE, onAdded);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemoved);
	}

	function onAdded(_:Event):Void
	{
		if (stage != null)
			stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}

	function onRemoved(_:Event):Void
	{
		if (stage != null)
			stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}

	function onKeyDown(e:KeyboardEvent):Void
	{
		if (backend.ui.PsychUIInputText.focusOn != null) return;
		if (visible && e.keyCode == Keyboard.F3)
		{
			extended = !extended;
			updateText();
		}
	}

	override function __enterFrame(deltaTime:Float):Void
	{
		final now:Float = haxe.Timer.stamp() * 1000.0;
		final cutoff:Float = now - 1000.0;
		var cap:Int = times.length;

		while (_timesCount > 0 && times[_timesHead] < cutoff)
		{
			_timesHead++;
			if (_timesHead >= cap) _timesHead = 0;
			_timesCount--;
		}

		if (_timesCount >= cap)
		{
			var newCap:Int = cap * 2;
			var next:Array<Float> = [for (_ in 0...newCap) 0.0];
			for (i in 0..._timesCount)
			{
				var src:Int = _timesHead + i;
				if (src >= cap) src -= cap;
				next[i] = times[src];
			}
			times = next;
			cap = newCap;
			_timesHead = 0;
		}

		var tail:Int = _timesHead + _timesCount;
		if (tail >= cap) tail -= cap;
		times[tail] = now;
		_timesCount++;

		if (deltaTime > 0 && deltaTime < 250)
			frameMs = frameMs > 0 ? frameMs + (deltaTime - frameMs) * 0.2 : deltaTime;

		if (updateInterval > 0)
		{
			deltaTimeout += deltaTime;
			if (deltaTimeout < updateInterval)
				return;
			deltaTimeout = 0.0;
		}

		var limit:Int = FlxG.updateFramerate > 0 ? FlxG.updateFramerate : _timesCount;
		currentFPS = _timesCount < limit ? _timesCount : limit;
		if (visible)
			updateText();
	}

	public dynamic function updateText():Void
	{
		var drawTarget:Int = FlxG.drawFramerate > 0 ? FlxG.drawFramerate : 60;
		var newColor:Int = currentFPS < drawTarget * 0.5 ? 0xFF0000 : baseColor;
		var colorChanged:Bool = newColor != lastColor;
		if (colorChanged)
		{
			lastColor = newColor;
			fpsFmt.color = newColor;
		}

		var memBytes:Float = memoryMegas;
		var procMemBytes:Float = processMemory;
		var showVRAM:Bool = (ClientPrefs.data != null && ClientPrefs.data.showVRAM);
		var vramBytes:Float = showVRAM ? backend.VRAMMonitor.getProcessVRAM() : -1;
		var glVramBytes:Float = showVRAM ? backend.VRAMMonitor.getOpenFLVRAM() : -1;
		var memKey:Float = Math.round(memBytes / 10240.0);
		var procMemKey:Float = procMemBytes > 0 ? Math.round(procMemBytes / 10240.0) : -1;
		var vramKey:Float = showVRAM ? Math.round(vramBytes / 10240.0) : -1;
		var glVramKey:Float = showVRAM ? Math.round(glVramBytes / 10240.0) : -1;
		var frameMs10:Int = extended ? Math.round(frameMs * 10) : -1;

		var curState:FlxState = extended ? FlxG.state : null;
		var curSub:FlxSubState = (curState != null) ? curState.subState : null;

		if (currentFPS == _lastFPS
			&& frameMs10 == _lastFrameMs10
			&& memKey == _lastMemBytes
			&& procMemKey == _lastProcMemBytes
			&& vramKey == _lastVramBytes
			&& glVramKey == _lastGlVramBytes
			&& extended == _lastExtended
			&& showVRAM == _lastShowVRAM
			&& curState == _lastStateRef
			&& curSub == _lastSubStateRef)
		{
			if (colorChanged && lastLineLen > 0)
				label.setTextFormat(fpsFmt, 0, lastLineLen);
			return;
		}

		_lastFPS = currentFPS;
		_lastFrameMs10 = frameMs10;
		_lastMemBytes = memKey;
		_lastProcMemBytes = procMemKey;
		_lastVramBytes = vramKey;
		_lastGlVramBytes = glVramKey;
		_lastExtended = extended;
		_lastShowVRAM = showVRAM;

		if (curState != _lastStateRef)
		{
			_lastStateRef = curState;
			if (curState != null)
			{
				var cls:String = Type.getClassName(Type.getClass(curState));
				_cachedStateName = cls.substr(cls.lastIndexOf(".") + 1);
			}
			else _cachedStateName = '';
		}
		if (curSub != _lastSubStateRef)
		{
			_lastSubStateRef = curSub;
			if (curSub != null)
			{
				var sub:String = Type.getClassName(Type.getClass(curSub));
				_cachedSubStateName = sub.substr(sub.lastIndexOf(".") + 1);
			}
			else _cachedSubStateName = '';
		}

		var firstLine:String = '$currentFPS FPS';
		if (extended)
			firstLine += ' (${frameMs10 / 10}ms)';

		var ramText:String = FlxStringUtil.formatBytes(memBytes);
		if (procMemBytes > 0)
			ramText += ' / ${FlxStringUtil.formatBytes(procMemBytes)}';

		var newText:String = firstLine + '\nRAM: $ramText';

		if (showVRAM)
		{
			newText += '\nVRAM: ${FlxStringUtil.formatBytes(vramBytes)}';
			if (glVramBytes > 0 && glVramBytes != vramBytes)
				newText += ' (GL: ${FlxStringUtil.formatBytes(glVramBytes)})';
		}

		if (extended && _cachedStateName.length > 0)
		{
			newText += '\nState: $_cachedStateName';
			if (_cachedSubStateName.length > 0)
				newText += ' ($_cachedSubStateName)';
		}

		if (label.text != newText)
		{
			label.text = newText;
			lastLineLen = firstLine.length;
			label.setTextFormat(fpsFmt, 0, lastLineLen);
			if (newText.length > lastLineLen)
				label.setTextFormat(subFmt, lastLineLen, newText.length);

			var w:Float = Math.ceil(label.textWidth) + 12;
			var h:Float = Math.ceil(label.textHeight) + 8;
			if (w != lastBgW || h != lastBgH)
			{
				lastBgW = w;
				lastBgH = h;
				graphics.clear();
				graphics.beginFill(0x000000, 0.55);
				graphics.drawRect(0, 0, w, h);
				graphics.endFill();
			}
		}
		else if (colorChanged && lastLineLen > 0)
		{
			label.setTextFormat(fpsFmt, 0, lastLineLen);
		}
	}

	inline function get_memoryMegas():Float
	{
		#if cpp
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
		#else
		return openfl.system.System.totalMemory;
		#end
	}

	inline function get_processMemory():Float
	{
		return backend.MemoryManager.getProcessMemoryBytes();
	}
}