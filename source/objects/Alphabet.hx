package objects;

import haxe.Json;
import openfl.utils.Assets;
import flixel.util.FlxDestroyUtil;

enum Alignment
{
	LEFT;
	CENTERED;
	RIGHT;
}

class Alphabet extends FlxSpriteGroup
{
	public var text(default, set):String;

	public var bold:Bool = false;
	public var letters:Array<AlphaCharacter> = [];
	var _letterPool:Array<AlphaCharacter> = [];

	public var isMenuItem:Bool = false;
	public var targetY:Int = 0;
	public var changeX:Bool = true;
	public var changeY:Bool = true;

	public var alignment(default, set):Alignment = LEFT;
	public var scaleX(default, set):Float = 1;
	public var scaleY(default, set):Float = 1;
	public var rows:Int = 0;

	public var distancePerItem:FlxPoint = FlxPoint.get(20, 120);
	public var startPosition:FlxPoint = FlxPoint.get(0, 0);

	public function new(x:Float, y:Float, text:String = "", ?bold:Bool = true)
	{
		super(x, y);

		this.startPosition.set(x, y);
		this.bold = bold;
		this.text = text;
	}

	public function setAlignmentFromString(align:String)
	{
		if(align==null) align='';
		switch(align.toLowerCase().trim())
		{
			case 'right': alignment=RIGHT;
			case 'center' | 'centered': alignment=CENTERED;
			default: alignment=LEFT;
		}
	}

	private function set_alignment(align:Alignment)
	{
		alignment = align;
		updateAlignment();
		return align;
	}

	private function updateAlignment()
	{
		for (letter in letters)
		{
			var newOffset:Float = switch (alignment)
			{
				case CENTERED: letter.rowWidth * 0.5;
				case RIGHT: letter.rowWidth;
				default: 0;
			};

			letter.offset.x -= letter.alignOffset;
			letter.alignOffset = newOffset * scale.x;
			letter.offset.x += letter.alignOffset;
		}
	}

	private function set_text(newText:String)
	{
		if (newText == null) newText = '';
		newText = newText.replace('\\n', '\n');
		clearLetters();
		createLetters(newText);
		updateAlignment();
		this.text = newText;
		return newText;
	}

	public function clearLetters()
	{
		var i:Int = letters.length - 1;
		while (i >= 0)
		{
			var letter:AlphaCharacter = letters[i];
			if (letter != null)
			{
				letter.kill();
				@:privateAccess letter.parent = null;
				remove(letter, true);
				_letterPool.push(letter);
			}
			i--;
		}
		letters.resize(0);
		rows = 0;
	}

	public function setScale(newX:Float, newY:Null<Float> = null)
	{
		var lastX:Float = scale.x;
		var lastY:Float = scale.y;
		if (newY == null) newY = newX;
		@:bypassAccessor scaleX = newX;
		@:bypassAccessor scaleY = newY;

		scale.x = newX;
		scale.y = newY;
		softReloadLetters(lastX != 0 ? newX / lastX : 1, lastY != 0 ? newY / lastY : 1);
	}

	private function set_scaleX(value:Float)
	{
		if (value == scaleX) return value;

		var ratio:Float = scale.x != 0 ? value / scale.x : 1;
		scale.x = value;
		scaleX = value;
		softReloadLetters(ratio, 1);
		return value;
	}

	private function set_scaleY(value:Float)
	{
		if (value == scaleY) return value;

		var ratio:Float = scale.y != 0 ? value / scale.y : 1;
		scale.y = value;
		scaleY = value;
		softReloadLetters(1, ratio);
		return value;
	}

	public function softReloadLetters(ratioX:Float = 1, ratioY:Null<Float> = null)
	{
		if (ratioY == null) ratioY = ratioX;

		for (letter in letters)
		{
			if (letter != null)
			{
				letter.alignOffset = 0;
				letter.setupAlphaCharacter(
					(letter.x - x) * ratioX + x,
					(letter.y - y) * ratioY + y
				);
			}
		}
		if (alignment != LEFT) updateAlignment();
	}

	override function update(elapsed:Float)
	{
		if (isMenuItem)
		{
			var lerpVal:Float = Math.exp(-elapsed * 9.6);
			if (changeX)
			{
				var destX:Float = (targetY * distancePerItem.x) + startPosition.x;
				if (Math.abs(destX - x) > 0.1)
					x = FlxMath.lerp(destX, x, lerpVal);
				else if (x != destX)
					x = destX;
			}
			if (changeY)
			{
				var destY:Float = (targetY * 1.3 * distancePerItem.y) + startPosition.y;
				if (Math.abs(destY - y) > 0.1)
					y = FlxMath.lerp(destY, y, lerpVal);
				else if (y != destY)
					y = destY;
			}
		}
		super.update(elapsed);
	}

	public function snapToPosition()
	{
		if (isMenuItem)
		{
			if (changeX)
				x = (targetY * distancePerItem.x) + startPosition.x;
			if (changeY)
				y = (targetY * 1.3 * distancePerItem.y) + startPosition.y;
		}
	}

	private static var Y_PER_ROW:Float = 85;

	private function createLetters(newText:String)
	{
		if(AlphaCharacter.allLetters==null) AlphaCharacter.loadAlphabetData();
		var consecutiveSpaces:Int = 0;
		var xPos:Float = 0;
		var rowData:Array<Float> = [];
		rows = 0;

		for (i in 0...newText.length)
		{
			var character:String = newText.charAt(i);
			if (character != '\n')
			{
				var spaceChar:Bool = (character == " " || (bold && character == "_"));
				if (spaceChar) consecutiveSpaces++;

				var lower:String = character.toLowerCase();
				if (AlphaCharacter.allLetters.exists(lower) && (!bold || !spaceChar))
				{
					if (consecutiveSpaces > 0)
					{
						xPos += 28 * consecutiveSpaces * scaleX;
						rowData[rows] = xPos;
						if (!bold && xPos >= FlxG.width * 0.65)
						{
							xPos = 0;
							rows++;
						}
					}
					consecutiveSpaces = 0;

					var letter:AlphaCharacter = (_letterPool.length > 0) ? _letterPool.pop() : new AlphaCharacter();
					if(letter.image!='alphabet') letter.image='alphabet';
					letter.revive();
					letter.visible = true;
					letter.alpha = 1;
					letter.angle = 0;
					letter.flipX = false;
					letter.flipY = false;
					letter.shader = null;
					letter.color = FlxColor.WHITE;
					letter.alignOffset = 0;
					letter.letterOffset[0] = 0;
					letter.letterOffset[1] = 0;
					letter.scale.set(scaleX, scaleY);
					letter.rowWidth = 0;
					@:privateAccess letter.parent = this;

					letter.setupAlphaCharacter(xPos, rows * Y_PER_ROW * scale.y, character, bold);

					letter.row = rows;
					var off:Float = bold ? 0 : 2;
					xPos += letter.width + (letter.letterOffset[0] + off) * scale.x;
					rowData[rows] = xPos;

					add(letter);
					letters.push(letter);
				}
			}
			else
			{
				xPos = 0;
				rows++;
			}
		}

		var invScaleX:Float = scale.x != 0 ? (1.0 / scale.x) : 1.0;
		for (letter in letters)
		{
			var rw:Null<Float> = rowData[letter.row];
			letter.rowWidth = (rw != null ? rw : 0) * invScaleX;
		}

		if (letters.length > 0) rows++;
	}

	override function destroy()
	{
		for (letter in _letterPool)
			FlxDestroyUtil.destroy(letter);
		_letterPool = [];
		letters = [];
		distancePerItem = FlxDestroyUtil.put(distancePerItem);
		startPosition = FlxDestroyUtil.put(startPosition);
		super.destroy();
	}
}

typedef Letter = {
	?anim:Null<String>,
	?offsets:Array<Float>,
	?offsetsBold:Array<Float>
}

class AlphaCharacter extends FlxSprite
{
	public var image(default, set):String;

	public static var allLetters:Map<String, Null<Letter>>;

	public static function loadAlphabetData(request:String = 'alphabet')
	{
		var path:String = Paths.getPath('images/$request.json');
		#if MODS_ALLOWED
		if (!FileSystem.exists(path))
		#else
		if (!Assets.exists(path, TEXT))
		#end
			path = Paths.getPath('images/alphabet.json');

		allLetters = new Map<String, Null<Letter>>();
		try
		{
			#if MODS_ALLOWED
			var data:Dynamic = Json.parse(File.getContent(path));
			#else
			var data:Dynamic = Json.parse(Assets.getText(path));
			#end

			if(data!=null)
			{
				if (data.allowed != null && data.allowed.length > 0)
				{
					for (i in 0...data.allowed.length)
					{
						var char:String = data.allowed.charAt(i);
						if (char == ' ') continue;
						allLetters.set(char.toLowerCase(), null);
					}
				}

			if (data.characters != null)
			{
				for (char in Reflect.fields(data.characters))
				{
					var letterData = Reflect.field(data.characters, char);
					var character:String = char.toLowerCase().substr(0, 1);
					if ((letterData.animation != null || letterData.normal != null || letterData.bold != null) && allLetters.exists(character))
					{
						var normal:Array<Float> = letterData.normal;
						var bold:Array<Float> = letterData.bold;
						allLetters.set(character,{anim:letterData.animation,offsets:normal!=null && normal.length>=2 ? normal : null,offsetsBold:bold!=null && bold.length>=2 ? bold : null});
					}
				}
			}
			}
		}
		catch(e:Dynamic)
		{
			FlxG.log.error('Error on loading alphabet data: $e');
		}

		if (!allLetters.exists('?'))
			allLetters.set('?', {anim: 'question'});
	}

	var parent:Alphabet;
	public var alignOffset:Float = 0;
	public var letterOffset:Array<Float> = [0, 0];

	public var row:Int = 0;
	public var rowWidth:Float = 0;
	public var character:String = '?';

	public function new()
	{
		super(0, 0);
		image = 'alphabet';
		antialiasing = ClientPrefs.data.antialiasing;
	}

	public var curLetter:Letter = null;
	public function setupAlphaCharacter(x:Float, y:Float, ?character:String = null, ?bold:Null<Bool> = null)
	{
		this.x = x;
		this.y = y;

		if (parent != null)
		{
			if (bold == null) bold = parent.bold;
			this.scale.set(parent.scaleX, parent.scaleY);
		}

		if (character != null)
		{
			this.character = character;
			var lowercase:String = this.character.toLowerCase();
			curLetter = allLetters.exists(lowercase) ? allLetters.get(lowercase) : allLetters.get('?');

			var postfix:String = '';
			if (!bold)
			{
				if (isTypeAlphabet(lowercase))
					postfix = (lowercase != this.character) ? ' uppercase' : ' lowercase';
				else
					postfix = ' normal';
			}
			else postfix = ' bold';

			var alphaAnim:String = (curLetter != null && curLetter.anim != null) ? curLetter.anim : lowercase;
			var anim:String = alphaAnim + postfix;
			if (!animation.exists(anim))
				animation.addByPrefix(anim, anim, 24);
			animation.play(anim, true);

			if (animation.curAnim == null)
			{
				if (postfix != ' bold') postfix = ' normal';
				anim = 'question' + postfix;
				if (!animation.exists(anim))
					animation.addByPrefix(anim, anim, 24);
				animation.play(anim, true);
			}
		}
		updateHitbox();
	}

	public static function isTypeAlphabet(c:String)
	{
		var ascii = StringTools.fastCodeAt(c, 0);
		return (ascii >= 65 && ascii <= 90)
			|| (ascii >= 97 && ascii <= 122)
			|| (ascii >= 192 && ascii <= 214)
			|| (ascii >= 216 && ascii <= 246)
			|| (ascii >= 248 && ascii <= 255);
	}

	private function set_image(name:String)
	{
		if(name==image && frames!=null) return name;
		var loaded = Paths.getSparrowAtlas(name);
		if (loaded == null) return image;

		if (frames == null)
		{
			image = name;
			frames = loaded;
			return name;
		}

		var lastAnim:String = (animation != null) ? animation.name : null;
		image = name;
		frames = loaded;
		if (parent != null)
			this.scale.set(parent.scaleX, parent.scaleY);
		alignOffset = 0;

		if (lastAnim != null)
		{
			animation.addByPrefix(lastAnim, lastAnim, 24);
			animation.play(lastAnim, true);
			updateHitbox();
		}
		return name;
	}

	public function updateLetterOffset()
	{
		if (animation.curAnim == null) return;

		letterOffset[0] = 0;
		letterOffset[1] = 0;

		var add:Float = 110;
		if (animation.curAnim.name.endsWith('bold'))
		{
			if (curLetter != null && curLetter.offsetsBold != null && curLetter.offsetsBold.length >= 2)
			{
				letterOffset[0] = curLetter.offsetsBold[0];
				letterOffset[1] = curLetter.offsetsBold[1];
			}
			add = 70;
		}
		else if (curLetter != null && curLetter.offsets != null && curLetter.offsets.length >= 2)
		{
			letterOffset[0] = curLetter.offsets[0];
			letterOffset[1] = curLetter.offsets[1];
		}
		add *= scale.y;
		offset.set(letterOffset[0] * scale.x,letterOffset[1] * scale.y - (add - height));
	}

	override public function updateHitbox()
	{
		super.updateHitbox();
		updateLetterOffset();
	}
	override function destroy()
	{
		parent=null;
		curLetter=null;
		super.destroy();
	}
}