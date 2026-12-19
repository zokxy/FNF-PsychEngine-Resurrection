package objects;

class HealthIcon extends FlxSprite
{
	public var sprTracker:FlxSprite;
	private var isPlayer:Bool = false;
	private var char:String = '';

	public function new(char:String = 'face', isPlayer:Bool = false, ?allowGPU:Bool = true)
	{
		super();
		this.isPlayer = isPlayer;
		changeIcon(char, allowGPU);
		scrollFactor.set();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (sprTracker != null)
			setPosition(sprTracker.x + sprTracker.width + 12, sprTracker.y - 30);
	}

	private var iconOffsets:Array<Float> = [0, 0];
	public function changeIcon(char:String, ?allowGPU:Bool = true)
	{
		if (char == null || char.length == 0) char = 'face';
		if (this.char == char) return;

		var name:String = 'icons/' + char;
		if (!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-' + char;
		if (!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-face';

		var graphic = Paths.image(name, allowGPU);
		if (graphic == null || graphic.width <= 0 || graphic.height <= 0) return;

		var iSize:Float = Math.max(1, Math.round(graphic.width / graphic.height));
		var frameW:Int = Std.int(Math.max(1, Math.floor(graphic.width / iSize)));
		var frameH:Int = Std.int(Math.max(1, Math.floor(graphic.height)));

		if (this.char.length > 0 && animation.exists(this.char))
			animation.remove(this.char);

		loadGraphic(graphic, true, frameW, frameH);
		iconOffsets[0] = (width - 150) / iSize;
		iconOffsets[1] = (height - 150) / iSize;
		updateHitbox();

		animation.add(char, [for (i in 0...frames.frames.length) i], 0, false, isPlayer);
		animation.play(char);
		this.char = char;

		antialiasing = char.endsWith('-pixel') ? false : ClientPrefs.data.antialiasing;
	}

	public var autoAdjustOffset:Bool = true;
	override function updateHitbox()
	{
		super.updateHitbox();
		if (autoAdjustOffset)
		{
			offset.x = iconOffsets[0];
			offset.y = iconOffsets[1];
		}
	}

	inline public function getCharacter():String
		return char;
}