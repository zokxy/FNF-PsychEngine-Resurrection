package objects;

import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;

typedef BarBounds = {
	min:Float,
	max:Float
}

class Bar extends FlxSpriteGroup
{
	public var leftBar:FlxSprite;
	public var rightBar:FlxSprite;
	public var bg:FlxSprite;
	public var valueFunction:Void->Float = null;
	public var percent(default, set):Float = 0;
	public var bounds:BarBounds = {min: 0, max: 1};
	public var leftToRight(default, set):Bool = true;
	public var barCenter(default, null):Float = 0;

	public var barWidth(default, set):Int = 1;
	public var barHeight(default, set):Int = 1;
	public var barOffset:FlxPoint = FlxPoint.get(3, 3);

	public function new(x:Float, y:Float, image:String = 'healthBar', valueFunction:Void->Float = null, boundX:Float = 0, boundY:Float = 1)
	{
		super(x, y);

		this.valueFunction = valueFunction;

		var aa:Bool = ClientPrefs.data.antialiasing;
		bg = new FlxSprite().loadGraphic(Paths.image(image));
		bg.antialiasing = aa;

		var w:Int = Std.int(Math.max(1, bg.width));
		var h:Int = Std.int(Math.max(1, bg.height));
		@:bypassAccessor barWidth = Std.int(Math.max(1, w - 6));
		@:bypassAccessor barHeight = Std.int(Math.max(1, h - 6));

		leftBar = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
		leftBar.antialiasing = antialiasing = aa;

		rightBar = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
		rightBar.color = FlxColor.BLACK;
		rightBar.antialiasing = aa;

		add(leftBar);
		add(rightBar);
		add(bg);

		setBounds(boundX, boundY);
		regenerateClips();
	}

	public var enabled:Bool = true;
	override function update(elapsed:Float)
	{
		if (!enabled)
		{
			super.update(elapsed);
			return;
		}

		if (valueFunction != null)
		{
			if (bounds == null) bounds = {min: 0, max: 1};
			var bMin:Float = bounds.min;
			var bMax:Float = bounds.max;
			var span:Float = bMax - bMin;
			var v:Float = FlxMath.bound(valueFunction(), bMin, bMax);
			var pct:Float = (span != 0) ? ((v - bMin) / span) * 100 : 0;
			percent = Math.isNaN(pct) ? 0 : pct;
		}
		else percent = 0;

		super.update(elapsed);
	}

	public function setBounds(min:Float, max:Float)
	{
		if (bounds == null) bounds = {min: min, max: max};
		else
		{
			bounds.min = min;
			bounds.max = max;
		}

		var oldPercent:Float = percent;
		if (valueFunction != null)
		{
			var span:Float = max - min;
			var value:Float = FlxMath.bound(valueFunction(), min, max);
			var pct:Float = (span != 0) ? ((value - min) / span) * 100 : 0;
			percent = Math.isNaN(pct) ? 0 : pct;
		}
		else percent = 0;

		if (percent == oldPercent)
			updateBar();
	}

	public function setColors(left:Null<FlxColor> = null, right:Null<FlxColor> = null)
	{
		if (left != null && leftBar != null) leftBar.color = left;
		if (right != null && rightBar != null) rightBar.color = right;
	}

	public function updateBar()
	{
		if (leftBar == null || rightBar == null || bg == null) return;

		var value:Float = Math.isNaN(percent) ? 0 : FlxMath.bound(percent, 0, 100);
		var ratio:Float = leftToRight ? value * 0.01 : 1.0 - value * 0.01;
		var leftSize:Float = barWidth * ratio;

		leftBar.setPosition(bg.x, bg.y);
		rightBar.setPosition(bg.x, bg.y);

		var offX:Float = barOffset != null ? barOffset.x : 0;
		var offY:Float = barOffset != null ? barOffset.y : 0;

		var leftRect:FlxRect = leftBar.clipRect != null ? leftBar.clipRect : FlxRect.get();
		var rightRect:FlxRect = rightBar.clipRect != null ? rightBar.clipRect : FlxRect.get();

		leftRect.set(offX, offY, leftSize, barHeight);
		rightRect.set(offX + leftSize, offY, barWidth - leftSize, barHeight);

		barCenter = leftBar.x + leftSize + offX;

		leftBar.clipRect = leftRect;
		rightBar.clipRect = rightRect;
	}

	public function regenerateClips()
	{
		if (bg == null) return;
		var w:Int = Std.int(Math.max(1, bg.width));
		var h:Int = Std.int(Math.max(1, bg.height));
		if (leftBar != null)
		{
			leftBar.setGraphicSize(w, h);
			leftBar.updateHitbox();
			if (leftBar.clipRect == null) leftBar.clipRect = FlxRect.get(0, 0, w, h);
			else leftBar.clipRect.set(0, 0, w, h);
		}
		if (rightBar != null)
		{
			rightBar.setGraphicSize(w, h);
			rightBar.updateHitbox();
			if (rightBar.clipRect == null) rightBar.clipRect = FlxRect.get(0, 0, w, h);
			else rightBar.clipRect.set(0, 0, w, h);
		}
		updateBar();
	}

	override public function setPosition(X:Float = 0, Y:Float = 0):Void
	{
		super.setPosition(X, Y);
		updateBar();
	}

	override function set_x(Value:Float):Float
	{
		var oldX:Float = x;
		var res:Float = super.set_x(Value);
		if (res != oldX && leftBar != null && rightBar != null && bg != null)
			updateBar();
		return res;
	}

	override function set_y(Value:Float):Float
	{
		var oldY:Float = y;
		var res:Float = super.set_y(Value);
		if (res != oldY && leftBar != null && rightBar != null && bg != null)
			updateBar();
		return res;
	}

	private function set_percent(value:Float)
	{
		value = Math.isNaN(value) ? 0 : FlxMath.bound(value, 0, 100);

		if (value == percent) return value;

		percent = value;
		updateBar();
		return value;
	}

	private function set_leftToRight(value:Bool)
	{
		if (value == leftToRight) return value;
		leftToRight = value;
		updateBar();
		return value;
	}

	private function set_barWidth(value:Int)
	{
		value = Std.int(Math.max(1, value));
		if (value == barWidth) return value;
		barWidth = value;
		regenerateClips();
		return value;
	}

	private function set_barHeight(value:Int)
	{
		value = Std.int(Math.max(1, value));
		if (value == barHeight) return value;
		barHeight = value;
		regenerateClips();
		return value;
	}

	override function destroy()
	{
		if (leftBar != null && leftBar.clipRect != null)
			leftBar.clipRect = FlxDestroyUtil.put(leftBar.clipRect);
		if (rightBar != null && rightBar.clipRect != null)
			rightBar.clipRect = FlxDestroyUtil.put(rightBar.clipRect);

		barOffset = FlxDestroyUtil.put(barOffset);
		bounds = null;
		valueFunction = null;
		super.destroy();
	}
}
