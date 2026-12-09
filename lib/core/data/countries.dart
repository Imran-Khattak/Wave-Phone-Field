class CountryRow {
  const CountryRow(
    this.iso,
    this.name,
    this.dial,
    this.grouping,
    this.sizes,
    this.begins,
  );
  final String iso, name, dial, grouping;
  final List<int>? sizes;
  final String? begins;
}

/// Countries where a number is written with a leading 0 at home, which is dropped after the calling code.
final Set<String> kHomeZero = _homeZero.split(' ').toSet();

final List<CountryRow> kCountryRows = [
  for (final line in _table.trim().split('\n'))
    () {
      final f = line.split(';');
      return CountryRow(
        f[0],
        f[1],
        f[2],
        f[3] == '@' ? '(###) ###-####' : f[3],
        f[4].isEmpty ? null : f[4].split(',').map(int.parse).toList(),
        f[5].isEmpty ? null : f[5],
      );
    }(),
];

const _homeZero =
    'EG SS MA DZ LY LR SL GH NG CD SD RW ET SO KE TZ UG ZM MG RE YT ZW NA MW ZA ER NL BE FR IE AL FI AX BG LT MD AM MC UA RS ME XK HR SI BA MK RO CH SK LI AT GB GG IM JE SE DE PM PE CU AR BR CO VE GP MF BO EC GF PY MQ UY MY AU ID PH NZ TH KI JP KR VN KP KH LA CN BD TW TR IN PK AF LK MM LB JO SY IQ SA YE PS AE IL MN NP IR AZ GE KG';

const _table = r'''
US;United States;1;@;;
AG;Antigua & Barbuda;1;@;;268
AI;Anguilla;1;@;;264
AS;American Samoa;1;@;;684
BB;Barbados;1;@;;246
BM;Bermuda;1;@;;441
BS;Bahamas;1;@;;242
CA;Canada;1;@;;2(?:04|26|36|49|5(?:0|7)|63|73|89)|3(?:06|43|54|6|82)|4(?:03|1(?:6|8)|28|3(?:1|7|8)|50|68|74)|5(?:06|1(?:4|9)|48|79|8(?:1|4|7))|6(?:04|13|39|47|7|83)|7(?:0(?:5|9)|42|53|78|8(?:0|2))|8(?:07|19|2|67|7(?:3|9))|9(?:0(?:2|5)|42)
DM;Dominica;1;@;;767
DO;Dominican Republic;1;@;;8001|8[024]9
GD;Grenada;1;@;;473
GU;Guam;1;@;;671
JM;Jamaica;1;@;;658|876
KN;St. Kitts & Nevis;1;@;;869
KY;Cayman Islands;1;@;;345
LC;St. Lucia;1;@;;758
MP;Northern Mariana Islands;1;@;;670
MS;Montserrat;1;@;;664
PR;Puerto Rico;1;@;;787|939
SX;Sint Maarten;1;@;;721
TC;Turks & Caicos Islands;1;@;;649
TT;Trinidad & Tobago;1;@;;868
VC;St. Vincent & Grenadines;1;@;;784
VG;British Virgin Islands;1;@;;284
VI;U.S. Virgin Islands;1;@;;340
EG;Egypt;20;## ########;;
SS;South Sudan;211;### ### ###;;
MA;Morocco;212;# ## ## ## ##;;
DZ;Algeria;213;### ## ## ##;;
TN;Tunisia;216;## ### ###;;
LY;Libya;218;##-#######;;
GM;Gambia;220;### ####;7,9;
SN;Senegal;221;## ### ## ##;;
MR;Mauritania;222;## ## ## ##;;
ML;Mali;223;## ## ## ##;;
GN;Guinea;224;### ## ## ##;;
CI;Côte d’Ivoire;225;## ## ## ####;;
BF;Burkina Faso;226;## ## ## ##;;
NE;Niger;227;## ## ## ##;;
TG;Togo;228;## ## ## ##;;
BJ;Benin;229;## ## ## ## ##;;
MU;Mauritius;230;#### ####;;
LR;Liberia;231;## ### ####;7,9;
SL;Sierra Leone;232;## ######;;
GH;Ghana;233;## ### ####;;
NG;Nigeria;234;### ### ####;;
TD;Chad;235;## ## ## ##;;
CF;Central African Republic;236;## ## ## ##;;
CM;Cameroon;237;# ## ## ## ##;;
CV;Cabo Verde;238;### ## ##;;
ST;São Tomé & Príncipe;239;### ####;;
GQ;Equatorial Guinea;240;### ### ###;;
GA;Gabon;241;## ## ## ##;7,8;
CG;Congo - Brazzaville;242;## ### ####;;
CD;Congo - Kinshasa;243;### ### ###;7,9;
AO;Angola;244;### ### ###;;
GW;Guinea-Bissau;245;### ### ###;;
IO;British Indian Ocean Territory;246;### ####;;
AC;Ascension Island;247;#####;;
SC;Seychelles;248;# ### ###;;
SD;Sudan;249;## ### ####;;
RW;Rwanda;250;### ### ###;;
ET;Ethiopia;251;## ### ####;;
SO;Somalia;252;# #######;7,8,9;
DJ;Djibouti;253;## ## ## ##;;
KE;Kenya;254;### ######;;
TZ;Tanzania;255;### ### ###;;
UG;Uganda;256;### ######;;
BI;Burundi;257;## ## ## ##;;
MZ;Mozambique;258;## ### ####;;
ZM;Zambia;260;## #######;;
MG;Madagascar;261;## ## ### ##;;
RE;Réunion;262;### ## ## ##;;
YT;Mayotte;262;### ## ## ##;;2(?:6(?:8|9(?:0|1|5|6)))|639|7093
ZW;Zimbabwe;263;## ### ####;;
NA;Namibia;264;## ### ####;;
MW;Malawi;265;### ## ## ##;;
LS;Lesotho;266;#### ####;;
BW;Botswana;267;## ### ###;;
SZ;Eswatini;268;#### ####;;
KM;Comoros;269;### ## ##;;
ZA;South Africa;27;## ### ####;5,6,7,8,9;
SH;St. Helena;290;#####;;
TA;Tristan da Cunha;290;####;;8
ER;Eritrea;291;# ### ###;;
AW;Aruba;297;### ####;;
FO;Faroe Islands;298;## ## ##;;
GL;Greenland;299;## ## ##;;
GR;Greece;30;### ### ####;;
NL;Netherlands;31;# ########;9,11;
BE;Belgium;32;### ## ## ##;;
FR;France;33;# ## ## ## ##;;
ES;Spain;34;### ## ## ##;;
GI;Gibraltar;350;########;;
PT;Portugal;351;### ### ###;;
LU;Luxembourg;352;### ### ###;;
IE;Ireland;353;## ### ####;;
IS;Iceland;354;### ####;7,9;
AL;Albania;355;## ### ####;;
MT;Malta;356;#### ####;;
CY;Cyprus;357;## ######;;
FI;Finland;358;## #######;6,7,8,9,10;
AX;Åland Islands;358;## #######;6,7,8,9,10;18
BG;Bulgaria;359;## ### ###;8,9;
HU;Hungary;36;## ### ####;;
LT;Lithuania;370;### #####;;
LV;Latvia;371;## ### ###;;
EE;Estonia;372;#### ####;7,8;
MD;Moldova;373;### ## ###;;
AM;Armenia;374;## ######;;
BY;Belarus;375;## ###-##-##;;
AD;Andorra;376;### ###;6,9;
MC;Monaco;377;# ## ## ## ##;8,9;
SM;San Marino;378;## ## ## ##;;
UA;Ukraine;380;## ### ####;;
RS;Serbia;381;## #######;8,9,10;
ME;Montenegro;382;## ### ###;;
XK;Kosovo;383;## ### ###;;
HR;Croatia;385;## ### ####;8,9;
SI;Slovenia;386;## ### ###;;
BA;Bosnia & Herzegovina;387;## ### ###;8,9;
MK;North Macedonia;389;## ### ###;;
IT;Italy;39;### ### ####;9,10;
VA;Vatican City;39;### ### ####;9,10;06698
RO;Romania;40;### ### ###;;
CH;Switzerland;41;## ### ## ##;;
CZ;Czechia;420;### ### ###;;
SK;Slovakia;421;### ### ###;;
LI;Liechtenstein;423;### ### ###;7,9;
AT;Austria;43;### ######;7,8,9,10,11,12,13;
GB;United Kingdom;44;#### ######;;
GG;Guernsey;44;#### ######;;1481|7(?:781|839)
IM;Isle of Man;44;#### ######;;74576|(?:16|7[56])24
JE;Jersey;44;#### ######;;1534|7(?:509|797|829|937)
DK;Denmark;45;## ## ## ##;;
SE;Sweden;46;## ### ## ##;;
NO;Norway;47;### ## ###;;
SJ;Svalbard & Jan Mayen;47;### ## ###;;79
PL;Poland;48;### ### ###;;
DE;Germany;49;#### #######;10,11;
FK;Falkland Islands;500;#####;;
BZ;Belize;501;###-####;;
GT;Guatemala;502;#### ####;;
SV;El Salvador;503;#### ####;;
HN;Honduras;504;####-####;;
NI;Nicaragua;505;#### ####;;
CR;Costa Rica;506;#### ####;;
PA;Panama;507;####-####;7,8;
PM;St. Pierre & Miquelon;508;## ## ##;6,9;
HT;Haiti;509;## ## ####;;
PE;Peru;51;### ### ###;;
MX;Mexico;52;### ### ####;;
CU;Cuba;53;# #######;;
AR;Argentina;54;# ## ####-####;10,11;
BR;Brazil;55;## #####-####;10,11;
CL;Chile;56;# #### ####;;
CO;Colombia;57;### #######;;
VE;Venezuela;58;###-#######;;
GP;Guadeloupe;590;### ## ## ##;;
MF;St. Martin;590;### ## ## ##;;5907
BO;Bolivia;591;########;;
GY;Guyana;592;### ####;;
EC;Ecuador;593;## ### ####;;
GF;French Guiana;594;### ## ## ##;;
PY;Paraguay;595;### ######;;
MQ;Martinique;596;### ## ## ##;;
SR;Suriname;597;###-####;;
UY;Uruguay;598;## ### ###;;
CW;Curaçao;599;# ### ####;7,8;
BQ;Caribbean Netherlands;599;### ####;;[347]
MY;Malaysia;60;##-### ####;9,10;
AU;Australia;61;### ### ###;;
ID;Indonesia;62;###-###-###;9,10,11,12;
PH;Philippines;63;### ### ####;;
NZ;New Zealand;64;## ### ####;8,9,10;
SG;Singapore;65;#### ####;;
TH;Thailand;66;## ### ####;;
TL;Timor-Leste;670;#### ####;;
NF;Norfolk Island;672;# #####;;
BN;Brunei;673;### ####;;
NR;Nauru;674;### ####;;
PG;Papua New Guinea;675;#### ####;;
TO;Tonga;676;### ####;;
SB;Solomon Islands;677;## #####;5,7;
VU;Vanuatu;678;### ####;;
FJ;Fiji;679;### ####;;
PW;Palau;680;### ####;;
WF;Wallis & Futuna;681;## ## ##;;
CK;Cook Islands;682;## ###;;
NU;Niue;683;### ####;4,7;
WS;Samoa;685;## #####;7,10;
KI;Kiribati;686;########;;
NC;New Caledonia;687;##.##.##;;
TV;Tuvalu;688;## ####;6,7;
PF;French Polynesia;689;## ## ## ##;;
TK;Tokelau;690;####;4,5,6,7;
FM;Micronesia;691;### ####;;
MH;Marshall Islands;692;###-####;;
RU;Russia;7;### ###-##-##;;
KZ;Kazakhstan;7;### ### ####;;7
JP;Japan;81;##-####-####;;
KR;South Korea;82;##-####-####;9,10;
VN;Vietnam;84;### ### ###;;
KP;North Korea;850;### ### ####;;
HK;Hong Kong SAR China;852;#### ####;;
MO;Macao SAR China;853;#### ####;;
KH;Cambodia;855;## ### ###;8,9;
LA;Laos;856;## ## ### ###;9,10;
CN;China;86;### #### ####;;
BD;Bangladesh;880;####-######;;
TW;Taiwan;886;### ### ###;;
TR;Türkiye;90;### ### ## ##;;
IN;India;91;##### #####;;
PK;Pakistan;92;### #######;;
AF;Afghanistan;93;## ### ####;;
LK;Sri Lanka;94;## ### ####;;
MM;Myanmar (Burma);95;# ### ####;7,8,9,10;
MV;Maldives;960;###-####;;
LB;Lebanon;961;## ### ###;7,8;
JO;Jordan;962;# #### ####;;
SY;Syria;963;### ### ###;;
IQ;Iraq;964;### ### ####;;
KW;Kuwait;965;### #####;;
SA;Saudi Arabia;966;## ### ####;;
YE;Yemen;967;### ### ###;;
OM;Oman;968;#### ####;;
PS;Palestinian Territories;970;### ### ###;;
AE;United Arab Emirates;971;## ### ####;;
IL;Israel;972;##-###-####;;
BH;Bahrain;973;#### ####;;
QA;Qatar;974;#### ####;;
BT;Bhutan;975;## ## ## ##;;
MN;Mongolia;976;#### ####;;
NP;Nepal;977;###-#######;;
IR;Iran;98;### ### ####;;
TJ;Tajikistan;992;## ### ####;;
TM;Turkmenistan;993;## ######;;
AZ;Azerbaijan;994;## ### ## ##;;
GE;Georgia;995;### ## ## ##;;
KG;Kyrgyzstan;996;### ### ###;;
UZ;Uzbekistan;998;## ### ## ##;;
''';
