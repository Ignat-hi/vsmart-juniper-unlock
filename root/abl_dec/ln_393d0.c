__int64 __fastcall sub_393D0(__int64 a1, __int64 a2)
{
  _QWORD *v2; // x19
  unsigned __int64 v3; // x21
  __int64 v5; // x22
  _QWORD *v6; // x0
  __int64 v7; // x9
  __int64 v8; // x23
  __int64 v9; // x0
  int v10; // w2
  __int64 v11; // x8
  __int64 v12; // x9
  unsigned __int64 v13; // x10
  __int64 v14; // x0
  __int64 v15; // x0
  int v16; // w9
  unsigned __int64 v17; // x10
  int v18; // w9
  unsigned __int64 v19; // x9
  __int64 result; // x0
  const char *v21; // x0
  __int64 (__fastcall *v22)(__int64, __int64, __int64); // x21
  __int64 v23; // x0
  __int64 v24; // x0
  __int64 v25; // x0
  __int64 v26; // x0
  __int64 v27; // x1

  v5 = *(_QWORD *)sub_3E5DC();
  v6 = (_QWORD *)sub_3E804();
  *v6 = v5 - 32;
  v8 = *(_QWORD *)(v7 + 424);
  *(_QWORD *)(v5 - 8) = v8;
  v9 = sub_286C4(v6);
  if ( (_BYTE)v9 != 0 )
  {
    v9 = sub_3E6E8();
    if ( (_BYTE)v9 != 0 )
      v9 = sub_3E5B4(0x400000, "DataReady %d\n", v10);
  }
  if ( (byte_72414 & 1) == 0 )
  {
    result = sub_395D0(v3, a2);
    goto LABEL_25;
  }
  v11 = qword_72428;
  v12 = qword_72430;
  *(_DWORD *)(v5 - 20) = 0;
  v13 = v11 - v12;
  if ( v11 - v12 >= v3 )
    v13 = v3;
  qword_72430 = v13 + v12;
  if ( v13 + v12 == v11 )
  {
    v14 = sub_286C4(v9);
    if ( (_BYTE)v14 != 0 && (unsigned __int8)sub_3E79C(v14) != 0 )
      sub_3E794();
    v15 = sub_E658(v5 - 20);
    v16 = *(_DWORD *)(v5 - 20);
    v17 = (unsigned int)-v16;
    v18 = v16 + qword_72428 - 1;
    if ( qword_72428 >= v17 )
      v18 = 0;
    v19 = v18 & (unsigned int)v17;
    if ( qword_72458 > v19 )
      v15 = (*((__int64 (__fastcall **)(__int64, unsigned __int64, _QWORD))off_6B330 + 45))(
              a2 + qword_72428,
              v19 - qword_72428,
              0);
    sub_3AF94(v15);
    *(_QWORD *)(v5 - 16) = 0;
    if ( sub_3E954(512) < 0 )
    {
      v21 = "Failed to creat event for waiting flash completely";
    }
    else
    {
      result = sub_3E94C(*(_QWORD *)(v5 - 16), 2, 100000);
      if ( (result & 0x8000000000000000uLL) == 0 )
      {
LABEL_24:
        byte_72414 = 0;
        goto LABEL_25;
      }
      sub_3E9CC(*(_QWORD *)(v5 - 16));
      *(_QWORD *)(v5 - 16) = 0;
      v21 = "Failed to set timer for waiting flash completely";
    }
    result = sub_38224(v21);
    goto LABEL_24;
  }
  v22 = *(__int64 (__fastcall **)(__int64, __int64, __int64))(*(_QWORD *)sub_37768(v9) + 16LL);
  v23 = sub_381F4();
  v24 = v22(1, v23, a2 + qword_72430);
  result = sub_286C4(v24);
  if ( (_BYTE)result != 0 )
  {
    result = sub_3E6E8();
    if ( (_BYTE)result != 0 )
    {
      v25 = sub_381F4();
      result = sub_3E700(v25, "AcceptData: Send %d\n", v25);
    }
  }
LABEL_25:
  if ( v8 == *(_QWORD *)(v5 - 8) )
  {
    *v2 = v5;
  }
  else
  {
    v26 = sub_D774(result);
    return sub_395D0(v26, v27);
  }
  return result;
}
