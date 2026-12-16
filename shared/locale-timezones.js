"use strict";
window.SunriseTimeZones={
  directions:{
    "zh-TW":["西部","中部","東部"],"zh-CN":["西部","中部","东部"],"zh-HK":["西部","中部","東部"],
    en:["Western","Central","Eastern"],vi:["Phía tây","Miền trung","Phía đông"],ja:["西部","中部","東部"],
    th:["ตะวันตก","ตอนกลาง","ตะวันออก"],id:["Barat","Tengah","Timur"],ms:["Barat","Tengah","Timur"],
    fil:["Kanluran","Gitna","Silangan"],hi:["पश्चिमी","मध्य","पूर्वी"],ur:["مغربی","وسطی","مشرقی"],
    ta:["மேற்கு","மத்திய","கிழக்கு"],tr:["Batı","Orta","Doğu"],my:["အနောက်","အလယ်","အရှေ့"]
  },
  cities:{
    "Asia/Jakarta":"Jakarta","Asia/Makassar":"Makassar","Asia/Jayapura":"Jayapura",
    "Australia/Perth":"Perth","Australia/Adelaide":"Adelaide","Australia/Sydney":"Sydney"
  },
  language(){return localStorage.getItem("sunriseLanguage")||"en";},
  country(code,fallback){
    try{return new Intl.DisplayNames([this.language()],{type:"region"}).of(code.toUpperCase())||fallback;}
    catch(e){return fallback;}
  },
  label(text){
    const row=window.SunriseRuntimeLabels?.[text];
    return row?.[this.language()] || text;
  },
  city(zone,index){
    const l=this.language(),direction=(this.directions[l]||this.directions.en)[index];
    return direction+" ("+(this.cities[zone.value]||zone.name)+")";
  }
};
