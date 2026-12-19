package states;

import lime.system.Clipboard;

class ErrorState extends MusicBeatState
{
	public var acceptCallback:Void->Void;
	public var backCallback:Void->Void;
	public var errorMsg:String;

	public function new(error:String, accept:Void->Void = null, back:Void->Void = null)
	{
		this.errorMsg = error;
		this.acceptCallback = accept;
		this.backCallback = back;

		super();
	}

	public var errorSine:Float = 0;
	public var errorText:FlxText;
	var copyHint:FlxText;
	var copyTimer:Float = 0;

	override function create()
	{
		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = FlxColor.GRAY;
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.active = false;
		add(bg);
		bg.screenCenter();

		errorText = new FlxText(0, 0, FlxG.width - 260, errorMsg, 32);
		errorText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		errorText.scrollFactor.set();
		errorText.borderSize = 2;
		errorText.screenCenter();
		errorText.active = false;
		add(errorText);

		copyHint = new FlxText(20, FlxG.height - 34, FlxG.width - 40, 'Press C to Copy Error Message', 18);
		copyHint.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		copyHint.borderSize = 1.5;
		copyHint.alpha = 0.75;
		copyHint.scrollFactor.set();
		copyHint.active = false;
		add(copyHint);

		super.create();
	}

	override function update(elapsed:Float)
	{
		errorSine += elapsed * 3.0;
		errorText.alpha = 0.75 + 0.25 * Math.sin(errorSine);

		if (copyTimer > 0)
		{
			copyTimer -= elapsed;
			if (copyTimer <= 0)
			{
				copyHint.text = 'Press C to Copy Error Message';
				copyHint.color = FlxColor.WHITE;
			}
		}

		if (FlxG.keys.justPressed.C)
		{
			Clipboard.text = errorMsg;
			copyHint.text = 'Copied to Clipboard!';
			copyHint.color = FlxColor.LIME;
			copyTimer = 2.0;
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
		}
		else if (controls.ACCEPT && acceptCallback != null)
			acceptCallback();
		else if (controls.BACK && backCallback != null)
			backCallback();

		super.update(elapsed);
	}
}