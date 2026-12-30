package objects;

class TypedAlphabet extends Alphabet
{
	public var onFinish:Void->Void = null;
	public var finishedText:Bool = false;
	public var delay:Float = 0.05;
	public var sound:String = 'dialogue';
	public var volume:Float = 1;

	public function new(x:Float, y:Float, text:String = "", ?delay:Float = 0.05, ?bold:Bool = false)
	{
		super(x, y, text, bold);
		this.delay = delay;
	}

	override private function set_text(newText:String)
	{
		var res=super.set_text(newText);
		resetDialogue();
		return res;
	}

	override function destroy()
	{
		onFinish=null;
		super.destroy();
	}
	private var _curLetter:Int = -1;
	private var _timeToUpdate:Float = 0;

	override function update(elapsed:Float)
	{
		if (!finishedText)
		{
			if (letters.length == 0 || delay <= 0)
			{
				finishText();
			}
			else
			{
				var playedSound:Bool = false;
				_timeToUpdate += elapsed;
				while (_timeToUpdate >= delay)
				{
					_timeToUpdate -= delay;
					_curLetter++;
					if (_curLetter >= 0 && _curLetter < letters.length && letters[_curLetter] != null)
						letters[_curLetter].visible = true;

					if (!playedSound && sound != null && sound != '' && (delay > 0.025 || _curLetter % 2 == 0))
					{
						FlxG.sound.play(Paths.sound(sound), volume);
						playedSound = true;
					}

					if (_curLetter >= letters.length - 1)
					{
						finishedText = true;
						_timeToUpdate = 0;
						if (onFinish != null) onFinish();
						break;
					}
				}
			}
		}

		super.update(elapsed);
	}

	public function showCharacterUpTo(upTo:Int)
	{
		var start:Int = _curLetter < 0 ? 0 : _curLetter;
		var limit:Int = Std.int(Math.min(upTo, letters.length - 1));
		if (limit < start) return;

		for (i in start...limit + 1)
			if (letters[i] != null) letters[i].visible = true;
	}

	public function resetDialogue()
	{
		_curLetter = -1;
		finishedText = false;
		_timeToUpdate = 0;
		for (letter in letters)
			if (letter != null) letter.visible = false;
	}

	public function finishText()
	{
		if (finishedText) return;

		showCharacterUpTo(letters.length - 1);
		_curLetter = letters.length - 1;
		if (sound != null && sound != '') FlxG.sound.play(Paths.sound(sound), volume);
		finishedText = true;
		_timeToUpdate = 0;

		if (onFinish != null) onFinish();
	}
}