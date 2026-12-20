__int64 __fastcall sub_37808(__int64 a1)
{
  _QWORD *v1; // x0
  __int64 v2; // x22
  _QWORD *v3; // x19
  __int64 v4; // x2
  __int64 v5; // x1
  __int64 v6; // x23
  __int64 v7; // x0
  int v8; // w8
  int v9; // w8
  unsigned __int64 v10; // x20
  int v11; // w8
  int v12; // w0
  __int64 v13; // x20
  __int64 v14; // x1
  int v15; // w21
  __int64 (__fastcall *v16)(__int64, __int64, __int64); // x25
  __int64 v17; // x20
  __int64 v18; // x2
  __int64 v20; // x0

  v1 = (_QWORD *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  v4 = *v1 - 48LL;
  v5 = *v1 - 56LL;
  *v1 -= 64LL;
  v6 = qword_571A8;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  v7 = (*((__int64 (__fastcall **)(__int64, __int64, __int64))off_6B370 + 3))(v2 - 60, v5, v4);
  v8 = *(_DWORD *)(v2 - 60);
  if ( v8 != 2 )
  {
    if ( v8 == 1 )
    {
      v9 = *(_DWORD *)(v2 - 48);
      if ( v9 != 0 )
      {
        v10 = 0;
      }
      else
      {
        if ( (unsigned __int8)sub_286C4(v7) != 0 && (unsigned __int8)sub_37F30() != 0 )
          sub_2824C(0x400000, "Fastboot Device connected\n");
        v7 = (*((__int64 (__fastcall **)(__int64, __int64, __int64))off_6B370 + 2))(1, 511, qword_6B378);
        v9 = *(_DWORD *)(v2 - 48);
        v10 = v7;
      }
      if ( v9 == 1 )
      {
        v7 = sub_286C4(v7);
        if ( (_BYTE)v7 != 0 )
        {
          v7 = sub_37F30();
          if ( (_BYTE)v7 != 0 )
            v7 = sub_2824C(0x400000, "Fastboot Device disconnected\n");
        }
      }
      goto LABEL_42;
    }
LABEL_41:
    v10 = 0;
    goto LABEL_42;
  }
  if ( (*(_BYTE *)(v2 - 44) & 0xF) != 1 )
    goto LABEL_41;
  v11 = *(_DWORD *)(v2 - 48);
  if ( (*(_BYTE *)(v2 - 44) & 0x80) == 0 )
  {
    if ( v11 != 2 )
    {
      if ( v11 == 1 )
      {
        v12 = sub_3AD5C();
        v13 = *(_QWORD *)(v2 - 40);
        if ( v12 == 1 )
          v14 = sub_3AD4C();
        else
          v14 = qword_6B378;
        v7 = sub_393D0(v13, v14);
        goto LABEL_41;
      }
      goto LABEL_35;
    }
    v10 = 21;
    v7 = sub_37F18(v7);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_37F10();
      if ( (_BYTE)v7 != 0 )
        goto LABEL_31;
    }
    goto LABEL_36;
  }
  if ( v11 == 2 )
  {
    v10 = 21;
    v7 = sub_37F18(v7);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_37F10();
      if ( (_BYTE)v7 != 0 )
LABEL_31:
        v7 = sub_37F20();
    }
LABEL_36:
    v7 = sub_286C4(v7);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_37F10();
      if ( (_BYTE)v7 != 0 )
        v7 = sub_2824C(0x80000000LL, "Error, should not happen! Check your USB connection");
    }
    goto LABEL_42;
  }
  if ( v11 != 1 )
  {
    v7 = sub_286C4(v7);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_37F10();
      if ( (_BYTE)v7 != 0 )
        v7 = sub_37F20();
    }
LABEL_35:
    v10 = 0x8000000000000007uLL;
    goto LABEL_36;
  }
  if ( (unsigned __int8)sub_286C4(v7) != 0 && (unsigned __int8)sub_37F30() != 0 )
    sub_2824C(0x400000, "UsbDeviceTransferStatusCompleteOK\n");
  v15 = sub_3AD5C();
  v16 = *((__int64 (__fastcall **)(__int64, __int64, __int64))off_6B370 + 2);
  v17 = sub_381F4();
  if ( v15 == 1 )
    v18 = sub_3AD4C();
  else
    v18 = qword_6B378;
  v7 = v16(1, v17, v18);
  v10 = v7;
  if ( v7 < 0 )
    goto LABEL_36;
LABEL_42:
  if ( v6 == *(_QWORD *)(v2 - 8) )
  {
    *v3 = v2;
    return v10;
  }
  else
  {
    v20 = sub_D774(v7);
    return sub_37AAC(v20);
  }
}
