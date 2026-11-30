package debug;

import flixel.FlxG;
import flixel.util.FlxStringUtil;
import openfl.display.GradientType;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.geom.Matrix;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import openfl.ui.Keyboard;

class FPSCounter extends Sprite
{
	public var currentFPS(default, null):Int = 0;
	public var memoryMegas(get, never):Float;
	public var updateInterval:Float = 50.0;
	public var showGraph:Bool = false;

	@:noCompletion private var times:Array<Float> = [];
	var _timesHead:Int = 0;
	var deltaTimeout:Float = 0.0;
	var smoothMs:Float = 16.6;
	var smoothRatio:Float = 1.0;

	var history:Array<Float> = [];
	final maxHistory:Int = 60;

	var label:TextField;
	var bgMatrix:Matrix = new Matrix();
	var fpsFmt:TextFormat;
	var unitFmt:TextFormat;
	var subFmt:TextFormat;
	var baseColor:Int;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0xFFFFFF)
	{
		super();

		this.x = 0;
		this.y = y;
		this.baseColor = (color == 0x000000) ? 0xFFFFFF : color;

		mouseEnabled = false;
		mouseChildren = false;

		fpsFmt = new TextFormat("_sans", 15, baseColor, true);
		unitFmt = new TextFormat("_sans", 11, 0xCCCCCC, true);
		subFmt = new TextFormat("_sans", 11, 0xBDBDBD, false);

		label = new TextField();
		label.x = 10;
		label.y = 4;
		label.selectable = false;
		label.mouseEnabled = false;
		label.wordWrap = false;
		label.multiline = true;
		label.autoSize = TextFieldAutoSize.LEFT;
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
		if (visible && e.keyCode == Keyboard.F3)
		{
			showGraph = !showGraph;
			updateText();
		}
	}

	private override function __enterFrame(deltaTime:Float):Void
	{
		final now:Float = haxe.Timer.stamp() * 1000;
		times.push(now);

		final cutoff:Float = now - 1000;
		while (_timesHead < times.length && times[_timesHead] < cutoff)
			_timesHead++;

		if (_timesHead > 256)
		{
			times.splice(0, _timesHead);
			_timesHead = 0;
		}

		if (deltaTime > 0 && deltaTime < 250)
			smoothMs += (deltaTime - smoothMs) * 0.15;

		if (updateInterval > 0)
		{
			deltaTimeout += deltaTime;
			if (deltaTimeout < updateInterval)
				return;
			deltaTimeout = 0.0;
		}

		var maxFps:Int = FlxG.updateFramerate > 0 ? FlxG.updateFramerate : 60;
		var count:Int = times.length - _timesHead;
		currentFPS = count < maxFps ? count : maxFps;

		var drawTarget:Int = FlxG.drawFramerate > 0 ? FlxG.drawFramerate : maxFps;
		var ratio:Float = currentFPS / drawTarget;
		if (ratio < 0) ratio = 0;
		if (ratio > 1) ratio = 1;
		smoothRatio += (ratio - smoothRatio) * 0.25;

		history.push(ratio);
		if (history.length > maxHistory)
			history.shift();

		if (visible)
			updateText();
	}

	public dynamic function updateText():Void
	{
		var accent:Int = getStatusColor();
		fpsFmt.color = accent;

		var fpsNum:String = '$currentFPS';
		var unitPart:String = showGraph ? ' FPS  ${Math.round(smoothMs * 10) / 10}ms' : ' FPS';
		var body:String = '\nRAM: ${FlxStringUtil.formatBytes(memoryMegas)}';

		if (ClientPrefs.data != null && ClientPrefs.data.showVRAM)
		{
			var vram:Float = backend.VRAMMonitor.getProcessVRAM();
			var glVram:Float = backend.VRAMMonitor.getOpenFLVRAM();
			body += '\nVRAM: ${FlxStringUtil.formatBytes(vram)}';
			if (glVram > 0 && glVram != vram)
				body += ' (GL: ${FlxStringUtil.formatBytes(glVram)})';
		}

		var full:String = fpsNum + unitPart + body;
		label.text = full;

		var p1:Int = fpsNum.length;
		var p2:Int = p1 + unitPart.length;
		label.setTextFormat(fpsFmt, 0, p1);
		label.setTextFormat(unitFmt, p1, p2);
		label.setTextFormat(subFmt, p2, full.length);

		var baseH:Float = Math.max(36, label.textHeight + 8);
		var w:Float = Math.max(150, label.textWidth + 52);
		var h:Float = showGraph ? baseH + 28 : baseH;

		drawBackdrop(w, h, baseH, accent);
	}

	function drawBackdrop(w:Float, h:Float, baseH:Float, accent:Int):Void
	{
		graphics.clear();

		bgMatrix.createGradientBox(w, h, 0, 0, 0);
		graphics.beginGradientFill(GradientType.LINEAR, [0x000000, 0x000000, 0x000000], [0.68, 0.42, 0.0], [0, 145, 255], bgMatrix);
		graphics.drawRect(0, 0, w, h);
		graphics.endFill();

		graphics.beginFill(0xFFFFFF, 0.14);
		graphics.drawRect(0, 0, 2, h);
		graphics.endFill();

		var fillH:Float = h * smoothRatio;
		graphics.beginFill(accent, 0.9);
		graphics.drawRect(0, h - fillH, 2, fillH);
		graphics.endFill();

		if (showGraph && history.length > 1)
		{
			var gx:Float = 10;
			var gy:Float = baseH + 2;
			var gw:Float = w - 42;
			var gh:Float = 20;
			var step:Float = gw / (maxHistory - 1);
			var offset:Int = maxHistory - history.length;

			graphics.beginFill(accent, 0.12);
			var firstX:Float = gx + offset * step;
			graphics.moveTo(firstX, gy + gh);
			for (i in 0...history.length)
				graphics.lineTo(gx + (offset + i) * step, gy + gh - history[i] * gh);
			graphics.lineTo(gx + (offset + history.length - 1) * step, gy + gh);
			graphics.lineTo(firstX, gy + gh);
			graphics.endFill();

			graphics.lineStyle(1, accent, 0.85);
			for (i in 0...history.length)
			{
				var px:Float = gx + (offset + i) * step;
				var py:Float = gy + gh - history[i] * gh;
				if (i == 0) graphics.moveTo(px, py);
				else graphics.lineTo(px, py);
			}
			graphics.lineStyle();
		}
	}

	inline function getStatusColor():Int
	{
		var drawTarget:Int = FlxG.drawFramerate > 0 ? FlxG.drawFramerate : 60;
		if (currentFPS < drawTarget * 0.5) return 0xFF3B30;
		if (currentFPS < drawTarget * 0.75) return 0xFFCC44;
		return baseColor;
	}

	inline function get_memoryMegas():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
}