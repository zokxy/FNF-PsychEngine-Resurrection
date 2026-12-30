package psychlua;

class TextFunctions
{
	static function getTxt(tag:String):FlxText
	{
		if(tag==null || tag.length==0) return null;
		var o:Dynamic;
		if(tag.indexOf('.')!=-1)
		{
			var s=LuaUtils.splitPath(tag);
			o=LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(s),s[s.length-1]);
		}
		else o=LuaUtils.getObjectDirectly(tag);
		return Std.isOfType(o,FlxText) ? cast o : null;
	}

	public static function implement(funk:FunkinLua)
	{
		var lua=funk.lua;

		Lua_helper.add_callback(lua,"makeLuaText",function(tag:String,?text:String='',?width:Int=0,?x:Float=0,?y:Float=0) {
			if(tag==null) return;
			tag=tag.replace('.','');
			LuaUtils.destroyObject(tag);
			var t=new FlxText(x,y,width,text,16);
			t.setFormat(Paths.font("vcr.ttf"),16,FlxColor.WHITE,CENTER,FlxTextBorderStyle.OUTLINE,FlxColor.BLACK);
			if(PlayState.instance!=null) t.cameras=[PlayState.instance.camHUD];
			t.scrollFactor.set();
			t.borderSize=2;
			MusicBeatState.getVariables().set(tag,t);
		});

		Lua_helper.add_callback(lua,"setTextString",function(tag:String,text:String) {
			var o=getTxt(tag);
			if(o!=null) { o.text=text; return true; }
			FunkinLua.luaTrace("setTextString: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextSize",function(tag:String,size:Int) {
			var o=getTxt(tag);
			if(o!=null) { o.size=size; return true; }
			FunkinLua.luaTrace("setTextSize: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextWidth",function(tag:String,width:Float) {
			var o=getTxt(tag);
			if(o!=null) { o.fieldWidth=width; return true; }
			FunkinLua.luaTrace("setTextWidth: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextHeight",function(tag:String,height:Float) {
			var o=getTxt(tag);
			if(o!=null) { o.fieldHeight=height; return true; }
			FunkinLua.luaTrace("setTextHeight: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextAutoSize",function(tag:String,value:Bool) {
			var o=getTxt(tag);
			if(o!=null) { o.autoSize=value; return true; }
			FunkinLua.luaTrace("setTextAutoSize: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextBorder",function(tag:String,size:Float,color:String,?style:String='outline') {
			var o=getTxt(tag);
			if(o!=null)
			{
				CoolUtil.setTextBorderFromString(o,size>0 ? style : 'none');
				if(size>0) o.borderSize=size;
				o.borderColor=CoolUtil.colorFromString(color);
				return true;
			}
			FunkinLua.luaTrace("setTextBorder: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextColor",function(tag:String,color:String) {
			var o=getTxt(tag);
			if(o!=null) { o.color=CoolUtil.colorFromString(color); return true; }
			FunkinLua.luaTrace("setTextColor: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextFont",function(tag:String,newFont:String) {
			var o=getTxt(tag);
			if(o!=null) { o.font=Paths.font(newFont); return true; }
			FunkinLua.luaTrace("setTextFont: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextItalic",function(tag:String,italic:Bool) {
			var o=getTxt(tag);
			if(o!=null) { o.italic=italic; return true; }
			FunkinLua.luaTrace("setTextItalic: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});
		Lua_helper.add_callback(lua,"setTextAlignment",function(tag:String,alignment:String='left') {
			var o=getTxt(tag);
			if(o!=null)
			{
				o.alignment=LEFT;
				if(alignment!=null) switch(alignment.trim().toLowerCase())
				{
					case 'right': o.alignment=RIGHT;
					case 'center': o.alignment=CENTER;
					case 'justify': o.alignment=JUSTIFY;
				}
				return true;
			}
			FunkinLua.luaTrace("setTextAlignment: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return false;
		});

		Lua_helper.add_callback(lua,"getTextString",function(tag:String) {
			var o=getTxt(tag);
			if(o!=null && o.text!=null) return o.text;
			FunkinLua.luaTrace("getTextString: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return null;
		});
		Lua_helper.add_callback(lua,"getTextSize",function(tag:String) {
			var o=getTxt(tag);
			if(o!=null) return o.size;
			FunkinLua.luaTrace("getTextSize: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return -1;
		});
		Lua_helper.add_callback(lua,"getTextFont",function(tag:String) {
			var o=getTxt(tag);
			if(o!=null) return o.font;
			FunkinLua.luaTrace("getTextFont: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return null;
		});
		Lua_helper.add_callback(lua,"getTextWidth",function(tag:String) {
			var o=getTxt(tag);
			if(o!=null) return o.fieldWidth;
			FunkinLua.luaTrace("getTextWidth: Object "+tag+" doesn't exist!",false,false,FlxColor.RED);
			return 0;
		});

		Lua_helper.add_callback(lua,"addLuaText",function(tag:String) {
			var o:Dynamic=MusicBeatState.getVariables().get(tag);
			if(Std.isOfType(o,FlxText)) LuaUtils.getTargetInstance().add(cast o);
		});
		Lua_helper.add_callback(lua,"removeLuaText",function(tag:String,destroy:Bool=true) {
			var vars=MusicBeatState.getVariables();
			var o:Dynamic=vars.get(tag);
			if(!Std.isOfType(o,FlxText)) return;
			var t:FlxText=cast o;
			var inst:Dynamic=CustomSubstate.instance!=null ? CustomSubstate.instance : LuaUtils.getTargetInstance();
			inst.remove(t,true);
			if(destroy)
			{
				FlxTween.cancelTweensOf(t);
				t.destroy();
				vars.remove(tag);
			}
		});
	}
}