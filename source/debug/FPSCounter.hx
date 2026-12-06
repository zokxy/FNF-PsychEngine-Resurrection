package debug;

import flixel.FlxG;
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
	public var updateInterval:Float = 250.0;
	public var extended:Bool = false;

	@:noCompletion var times:Array<Float> = [];
	var _timesHead:Int = 0;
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
		stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}

	function onRemoved(_:Event):Void
	{
		if (stage != null)
			stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}

	function onKeyDown(e:KeyboardEvent):Void
	{
		if (visible && e.keyCode == Keyboard.F3)
		{
			extended = !extended;
			updateText();
		}
	}

	override function __enterFrame(deltaTime:Float):Void
	{
		final now = haxe.Timer.stamp() * 1000;
		times.push(now);

		final cutoff = now - 1000;
		while (_timesHead < times.length && times[_timesHead] < cutoff)
			_timesHead++;

		if (_timesHead > 256)
		{
			times.splice(0, _timesHead);
			_timesHead = 0;
		}

		if (deltaTime > 0 && deltaTime < 250)
			frameMs = frameMs > 0 ? frameMs + (deltaTime - frameMs) * 0.2 : deltaTime;

		if (updateInterval > 0)
		{
			deltaTimeout += deltaTime;
			if (deltaTimeout < updateInterval)
				return;
			deltaTimeout = 0.0;
		}

		var count = times.length - _timesHead;
		currentFPS = count < FlxG.updateFramerate ? count : FlxG.updateFramerate;
		if (visible)
			updateText();
	}

	public dynamic function updateText():Void
	{
		var drawTarget = FlxG.drawFramerate > 0 ? FlxG.drawFramerate : 60;
		var newColor = currentFPS < drawTarget * 0.5 ? 0xFF0000 : baseColor;
		var colorChanged = newColor != lastColor;
		if (colorChanged)
		{
			lastColor = newColor;
			fpsFmt.color = newColor;
		}

		var firstLine = '$currentFPS FPS';
		if (extended)
			firstLine += ' (${Math.round(frameMs * 10) / 10}ms)';

		var newText = firstLine + '\nRAM: ${FlxStringUtil.formatBytes(memoryMegas)}';

		if (ClientPrefs.data != null && ClientPrefs.data.showVRAM)
		{
			var vram = backend.VRAMMonitor.getProcessVRAM();
			var glVram = backend.VRAMMonitor.getOpenFLVRAM();
			newText += '\nVRAM: ${FlxStringUtil.formatBytes(vram)}';
			if (glVram > 0 && glVram != vram)
				newText += ' (GL: ${FlxStringUtil.formatBytes(glVram)})';
		}

		if (extended && FlxG.state != null)
		{
			var cls = Type.getClassName(Type.getClass(FlxG.state));
			newText += '\nState: ${cls.substr(cls.lastIndexOf(".") + 1)}';
			if (FlxG.state.subState != null)
			{
				var sub = Type.getClassName(Type.getClass(FlxG.state.subState));
				newText += ' (${sub.substr(sub.lastIndexOf(".") + 1)})';
			}
		}

		if (label.text != newText)
		{
			label.text = newText;
			lastLineLen = firstLine.length;
			label.setTextFormat(fpsFmt, 0, lastLineLen);
			if (newText.length > lastLineLen)
				label.setTextFormat(subFmt, lastLineLen, newText.length);

			var w = Math.ceil(label.textWidth) + 12;
			var h = Math.ceil(label.textHeight) + 8;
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
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
}