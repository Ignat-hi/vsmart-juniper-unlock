__int64 __fastcall sub_3AAC4(__int64 a1, unsigned int a2, char a3)
{
  _QWORD *v3; // x19
  unsigned int v6; // w22
  __int64 v7; // x24
  __int64 v8; // x8
  __int64 v9; // x25
  __int64 v10; // x0
  __int64 v11; // x0
  __int64 v12; // x0
  __int64 v13; // x0
  __int64 v14; // x0
  __int64 v15; // x0
  unsigned int v16; // w21
  const char *v17; // x0
  __int64 v18; // x1
  __int64 v19; // x0
  __int64 v20; // x0
  __int64 v21; // x0
  __int64 v22; // x22
  __int64 v23; // x8
  __int64 v24; // x9
  char v25; // zf
  __int64 v26; // x3
  const char *v27; // x0
  _DWORD *v28; // x0
  __int64 v29; // x0
  char v30; // w8
  __int64 v32; // x0

  v6 = a1;
  v7 = *(_QWORD *)sub_1370(a1);
  *(_QWORD *)sub_3E7F0() = v7 - 128;
  v9 = *(_QWORD *)(v8 + 424);
  *(_QWORD *)(v7 - 8) = v9;
  v10 = sub_40B90(v7 - 72);
  if ( v6 == 1 )
  {
    v11 = sub_228B8(v10);
  }
  else
  {
    v11 = 0;
    if ( v6 == 0 )
      v11 = sub_228A8(0);
  }
  if ( (unsigned __int8)v11 == (unsigned __int8)a2 )
  {
    v12 = sub_3E9D4();
    v13 = sub_3E7C8(v12);
    v14 = sub_3E7C0(v13);
    v15 = sub_3E694(v14);
    v16 = v15;
    if ( (unsigned __int64)(v15 + 1) >= 0x41 )
      sub_3E6F0(v15);
    v17 = (const char *)(v7 - 72);
    v18 = v16;
    goto LABEL_20;
  }
  v19 = sub_3F468(v11);
  if ( (_BYTE)v19 == 0 )
  {
    sub_3E7C0(v19);
    v18 = 16;
    v17 = "Session not ready\n";
LABEL_20:
    v21 = sub_3F480(v17, v18);
    v22 = 80;
    goto LABEL_36;
  }
  dword_72420 = 1;
  if ( (unsigned __int8)sub_286C4(v19) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
    sub_3E904();
  v20 = sub_3F480("unlock bootloader, force to use vsm lock\n", 48);
  if ( (unsigned int)sub_1E5C(v20) == 3 )
    goto LABEL_14;
  *(_DWORD *)(v7 - 112) = -1059231316;
  v28 = (_DWORD *)(v7 - 112);
  v28[1] = 300316346;
  v28[2] = -954260309;
  *(_DWORD *)(v7 - 124) = 24;
  v28[3] = 425678837;
  v28[4] = 0;
  v29 = sub_3E880(v7 - 112, 0, v7 - 120);
  if ( v29 != 0
    || (v29 = (*(__int64 (__fastcall **)(__int64, __int64, __int64))(*(_QWORD *)(v7 - 120) + 16LL))(
                3,
                v7 - 96,
                v7 - 124)) != 0x800000000000000EuLL )
  {
    if ( (unsigned __int8)sub_286C4(v29) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
      sub_3E904();
    v30 = 0;
  }
  else
  {
    if ( (unsigned __int8)sub_286C4(0x800000000000000EuLL) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
      sub_3E904();
    v30 = 1;
  }
  if ( a3 != 0 || (v30 & 1) != 0 )
  {
LABEL_14:
    v21 = sub_22A08(v6, a2);
    v22 = v21;
    if ( v21 == 0 )
      goto LABEL_36;
    sub_3E9D4();
    if ( v25 )
      v26 = v24;
    else
      v26 = v23;
    sub_41640(v7 - 72, 64, "\tSet device %a failed: %r", v26, v22);
    v27 = (const char *)(v7 - 72);
  }
  else
  {
    v21 = sub_1D230(v6, a2);
    v22 = v21;
    if ( v21 == 0 )
      goto LABEL_36;
    v27 = "Command not support: the display is not enabled";
  }
  v21 = sub_38224(v27);
LABEL_36:
  if ( v9 == *(_QWORD *)(v7 - 8) )
  {
    *v3 = v7;
    return v22;
  }
  else
  {
    v32 = sub_D774(v21);
    return sub_3AD4C(v32);
  }
}
