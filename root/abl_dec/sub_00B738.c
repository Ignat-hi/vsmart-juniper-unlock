_QWORD *__fastcall sub_B738(__int64 a1)
{
  _QWORD *v2; // x0
  _QWORD *v3; // x19

  v2 = (_QWORD *)sub_8A24(88);
  v3 = v2;
  if ( v2 != nullptr )
  {
    *v2 = a1;
    v2[3] = sub_A6E8;
    v2[4] = &loc_AEAC;
    v2[5] = sub_AEB4;
    v2[6] = &loc_B0D8;
    v2[7] = sub_B168;
    v2[8] = sub_B248;
    v2[9] = sub_B298;
    v2[10] = &loc_B640;
  }
  else if ( (unsigned __int8)sub_286C4(0) != 0 && (unsigned __int8)sub_B7F4() != 0 )
  {
    sub_B7EC();
  }
  return v3;
}
