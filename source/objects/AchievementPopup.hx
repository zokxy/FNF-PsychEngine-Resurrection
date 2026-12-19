package objects;

#if ACHIEVEMENTS_ALLOWED
import openfl.events.Event;
import openfl.geom.Matrix;
import flash.display.BitmapData;
import openfl.Lib;

class AchievementPopup extends openfl.display.Sprite
{
	public var onFinish:Void->Void = null;
	var lastScale:Float = 1;
	var _destroyed:Bool = false;

	public function new(achieve:String, onFinish:Void->Void)
	{
		super();
		this.onFinish = onFinish;

		graphics.beginFill(FlxColor.BLACK);
		graphics.drawRoundRect(0, 0, 420, 130, 16, 16);

		var graphic = null;
		var hasAntialias:Bool = ClientPrefs.data.antialiasing;
		var imagePath:String = 'achievements/$achieve';

		var achievement:Achievement = Achievements.exists(achieve) ? Achievements.get(achieve) : null;

		#if MODS_ALLOWED
		var lastMod = Mods.currentModDirectory;
		if (achievement != null) Mods.currentModDirectory = achievement.mod != null ? achievement.mod : '';
		#end

		if (Paths.fileExists('images/$imagePath-pixel.png', IMAGE))
		{
			graphic = Paths.image('$imagePath-pixel', false);
			hasAntialias = false;
		}
		else graphic = Paths.image(imagePath, false);

		#if MODS_ALLOWED
		Mods.currentModDirectory = lastMod;
		#end

		if (graphic == null) graphic = Paths.image('unknownMod', false);

		var sizeX:Float = 100;
		var sizeY:Float = 100;
		var imgX:Float = 15;
		var imgY:Float = 15;
		if (graphic != null && graphic.bitmap != null && graphic.bitmap.width > 0 && graphic.bitmap.height > 0)
		{
			var imgBmp:BitmapData = graphic.bitmap;
			graphics.beginBitmapFill(imgBmp, new Matrix(sizeX / imgBmp.width, 0, 0, sizeY / imgBmp.height, imgX, imgY), false, hasAntialias);
			graphics.drawRect(imgX, imgY, sizeX, sizeY);
		}

		var name:String = 'Unknown';
		var desc:String = 'Description not found';
		if (achievement != null)
		{
			if (achievement.name != null) name = Language.getPhrase('achievement_$achieve', achievement.name);
			if (achievement.description != null) desc = Language.getPhrase('description_$achieve', achievement.description);
		}

		var textX:Float = sizeX + imgX + 15;
		var textY:Float = imgY + 20;

		var text:FlxText = new FlxText(0, 0, 270, '', 16);
		text.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT);
		drawTextAt(text, name, textX, textY);
		drawTextAt(text, desc, textX, textY + 30);
		graphics.endFill();

		if (text.graphic != null && text.graphic.bitmap != null)
		{
			text.graphic.bitmap.dispose();
			text.graphic.bitmap.disposeImage();
		}
		text.destroy();

		FlxG.stage.addEventListener(Event.RESIZE, onResize);
		addEventListener(Event.ENTER_FRAME, update);
		FlxG.game.addChild(this);

		lastScale = Math.max(0.01, FlxG.stage.stageHeight / FlxG.height);
		this.x = 20 * lastScale;
		this.y = -130 * lastScale;
		this.scaleX = lastScale;
		this.scaleY = lastScale;
		intendedY = 20;
	}

	var bitmaps:Array<BitmapData> = [];
	function drawTextAt(text:FlxText, str:String, textX:Float, textY:Float)
	{
		text.text = str;
		text.updateHitbox();
		if (text.graphic == null || text.graphic.bitmap == null) return;

		var clonedBitmap:BitmapData = text.graphic.bitmap.clone();
		bitmaps.push(clonedBitmap);
		graphics.beginBitmapFill(clonedBitmap, new Matrix(1, 0, 0, 1, textX, textY), false, false);
		graphics.drawRect(textX, textY, text.width, text.height);
	}

	var lerpTime:Float = 0;
	var countedTime:Float = 0;
	var timePassed:Float = -1;
	public var intendedY:Float = 0;

	function update(e:Event)
	{
		if (_destroyed) return;

		if (timePassed < 0)
		{
			timePassed = Lib.getTimer();
			return;
		}

		var time = Lib.getTimer();
		var elapsed:Float = (time - timePassed) / 1000;
		timePassed = time;

		if (elapsed >= 0.5) return;

		countedTime += elapsed;
		if (countedTime < 3)
		{
			lerpTime = Math.min(1, lerpTime + elapsed);
			y = ((FlxEase.elasticOut(lerpTime) * (intendedY + 130)) - 130) * lastScale;
		}
		else
		{
			y -= FlxG.height * 2 * elapsed * lastScale;
			if (y <= -130 * lastScale)
				destroy();
		}
	}

	private function onResize(e:Event)
	{
		if (FlxG.stage.stageHeight <= 0) return;
		var mult:Float = FlxG.stage.stageHeight / FlxG.height;
		scaleX = mult;
		scaleY = mult;

		var ratio:Float = mult / lastScale;
		x *= ratio;
		y *= ratio;
		lastScale = mult;
	}

	public function destroy()
	{
		if (_destroyed) return;
		_destroyed = true;

		Achievements._popups.remove(this);

		if (FlxG.game != null && FlxG.game.contains(this))
			FlxG.game.removeChild(this);

		FlxG.stage.removeEventListener(Event.RESIZE, onResize);
		removeEventListener(Event.ENTER_FRAME, update);
		graphics.clear();
		deleteClonedBitmaps();

		if (onFinish != null)
		{
			var cb = onFinish;
			onFinish = null;
			cb();
		}
	}

	function deleteClonedBitmaps()
	{
		if (bitmaps == null) return;
		for (clonedBitmap in bitmaps)
		{
			if (clonedBitmap != null)
			{
				clonedBitmap.dispose();
				clonedBitmap.disposeImage();
			}
		}
		bitmaps = null;
	}
}
#end