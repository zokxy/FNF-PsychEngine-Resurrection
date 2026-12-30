package objects;

import openfl.utils.Assets;
import haxe.Json;

typedef MenuCharacterFile = {
	var image:String;
	var scale:Float;
	var position:Array<Int>;
	var idle_anim:String;
	var confirm_anim:String;
	var flipX:Bool;
	var antialiasing:Null<Bool>;
}

class MenuCharacter extends FlxSprite
{
	public var character:String;
	public var hasConfirmAnimation:Bool = false;
	private static var DEFAULT_CHARACTER:String = 'bf';

	public function new(x:Float, character:String = 'bf')
	{
		super(x);

		changeCharacter(character);
	}

	public function changeCharacter(?character:String='bf')
	{
		if(character==null) character='';
		if(character==this.character) return;

		this.character=character;
		visible=true;
		animation.destroyAnimations();
		scale.set(1,1);
		updateHitbox();
		offset.set();
		color=FlxColor.WHITE;
		alpha=1;
		hasConfirmAnimation=false;

		if(character=='')
		{
			visible=false;
			return;
		}

		var path=Paths.getPath('images/menucharacters/$character.json',TEXT);
		#if MODS_ALLOWED
		if(!FileSystem.exists(path))
		#else
		if(!Assets.exists(path))
		#end
		{
			path=Paths.getSharedPath('images/menucharacters/$DEFAULT_CHARACTER.json');
			color=FlxColor.BLACK;
			alpha=0.6;
		}

		var charFile:MenuCharacterFile=null;
		try
		{
			#if MODS_ALLOWED
			charFile=Json.parse(File.getContent(path));
			#else
			charFile=Json.parse(Assets.getText(path));
			#end
		}
		catch(e:Dynamic)
		{
			trace('Error loading menu character file of "$character": $e');
		}

		if(charFile==null || charFile.image==null)
		{
			visible=false;
			return;
		}

		frames=Paths.getSparrowAtlas('menucharacters/'+charFile.image);
		if(frames==null)
		{
			visible=false;
			return;
		}

		animation.addByPrefix('idle',charFile.idle_anim,24);

		var confirmAnim=charFile.confirm_anim;
		if(confirmAnim!=null && confirmAnim.length>0 && confirmAnim!=charFile.idle_anim)
		{
			animation.addByPrefix('confirm',confirmAnim,24,false);
			if(animation.getByName('confirm')!=null) hasConfirmAnimation=true;
		}
		flipX=(charFile.flipX==true);

		if(charFile.scale!=0 && charFile.scale!=1)
		{
			scale.set(charFile.scale,charFile.scale);
			updateHitbox();
		}
		if(charFile.position!=null && charFile.position.length>=2)
			offset.set(charFile.position[0],charFile.position[1]);
		animation.play('idle');

		antialiasing=(charFile.antialiasing!=false && ClientPrefs.data.antialiasing);
	}
}
