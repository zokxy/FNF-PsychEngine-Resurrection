package objects;

import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;

class Bar extends FlxSpriteGroup
{
	public var leftBar:FlxSprite;
	public var rightBar:FlxSprite;
	public var bg:FlxSprite;
	public var valueFunction:Void->Float = null;
	public var percent(default, set):Float = 0;
	public var bounds:Dynamic = {min: 0, max: 1};
	public var leftToRight(default, set):Bool = true;
	public var barCenter(default, null):Float = 0;

	public var barWidth(default, set):Int = 1;
	public var barHeight(default, set):Int = 1;
	public var barOffset:FlxPoint = FlxPoint.get(3, 3);

	public function new(x:Float, y:Float, image:String = 'healthBar', valueFunction:Void->Float = null, boundX:Float = 0, boundY:Float = 1)
	{
		super(x, y);

		this.valueFunction = valueFunction;
		setBounds(boundX, boundY);

		var aa:Bool = ClientPrefs.data.antialiasing;
		bg = new FlxSprite().loadGraphic(Paths.image(image));
		bg.antialiasing = aa;
		bg.active = false;

		var w:Int = Std.int(bg.width);
		var h:Int = Std.int(bg.height);
		@:bypassAccessor barWidth = Std.int(Math.max(1, w - 6));
		@:bypassAccessor barHeight = Std.int(Math.max(1, h - 6));

		leftBar = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
		leftBar.antialiasing = antialiasing = aa;
		leftBar.active = false;

		rightBar = new FlxSprite().makeGraphic(w, h, FlxColor.WHITE);
		rightBar.color = FlxColor.BLACK;
		rightBar.antialiasing = aa;
		rightBar.active = false;

		add(leftBar);
		add(rightBar);
		add(bg);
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
		bounds.min = min;
		bounds.max = max;
	}

	public function setColors(left:FlxColor = null, right:FlxColor = null)
	{
		if (left != null) leftBar.color = left;
		if (right != null) rightBar.color = right;
	}

	public function updateBar()
	{
		if (leftBar == null || rightBar == null) return;

		leftBar.setPosition(bg.x, bg.y);
		rightBar.setPosition(bg.x, bg.y);

		var ratio:Float = leftToRight ? (percent * 0.01) : (1.0 - percent * 0.01);
		var leftSize:Float = barWidth * ratio;

		leftBar.clipRect.set(barOffset.x, barOffset.y, leftSize, barHeight);
		rightBar.clipRect.set(barOffset.x + leftSize, barOffset.y, barWidth - leftSize, barHeight);

		barCenter = leftBar.x + leftSize + barOffset.x;

		leftBar.clipRect = leftBar.clipRect;
		rightBar.clipRect = rightBar.clipRect;
	}

	public function regenerateClips()
	{
		var w:Int = Std.int(bg.width);
		var h:Int = Std.int(bg.height);
		if (leftBar != null)
		{
			leftBar.setGraphicSize(w, h);
			leftBar.updateHitbox();
			if (leftBar.clipRect == null) leftBar.clipRect = new FlxRect(0, 0, w, h);
			else leftBar.clipRect.set(0, 0, w, h);
		}
		if (rightBar != null)
		{
			rightBar.setGraphicSize(w, h);
			rightBar.updateHitbox();
			if (rightBar.clipRect == null) rightBar.clipRect = new FlxRect(0, 0, w, h);
			else rightBar.clipRect.set(0, 0, w, h);
		}
		updateBar();
	}

	private function set_percent(value:Float)
	{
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
		if (value == barWidth) return value;
		barWidth = value;
		regenerateClips();
		return value;
	}

	private function set_barHeight(value:Int)
	{
		if (value == barHeight) return value;
		barHeight = value;
		regenerateClips();
		return value;
	}

	override function destroy()
	{
		barOffset = FlxDestroyUtil.put(barOffset);
		super.destroy();
	}
}