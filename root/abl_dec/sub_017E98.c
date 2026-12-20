__int64 __fastcall sub_17E98(__int64 a1)
{
  _QWORD *v1; // x0
  __int64 v2; // x24
  _QWORD *v3; // x19
  __int64 v4; // x25
  __int64 v5; // x0
  __int64 v6; // x20
  __int64 v7; // x0
  __int64 v9; // x0

  v1 = (_QWORD *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  *v1 -= 16LL;
  v4 = qword_571A8;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  v5 = (*((__int64 (__fastcall **)(__int64 *, _QWORD))off_6B330 + 40))(qword_55FC0, 0);
  if ( v5 != 0 )
  {
    v6 = v5;
    v7 = sub_286C4(v5);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_286F0(0x80000000LL);
      if ( (_BYTE)v7 != 0 )
        v7 = sub_2824C(0x80000000LL, "Unable to locate VB protocol: %r\n", v6);
    }
  }
  else
  {
    v7 = (*(__int64 (**)(void))(*(_QWORD *)(v2 - 16) + 8LL))();
    v6 = v7;
    if ( v7 != 0 )
    {
      v7 = sub_286C4(v7);
      if ( (_BYTE)v7 != 0 )
      {
        v7 = sub_286F0(0x80000000LL);
        if ( (_BYTE)v7 != 0 )
          v7 = sub_2824C(0x80000000LL, "VBRwDevice failed with: %r\n", v6);
      }
    }
  }
  if ( v4 == *(_QWORD *)(v2 - 8) )
  {
    *v3 = v2;
    return v6;
  }
  else
  {
    v9 = sub_D774(v7);
    return sub_17FA8(v9);
  }
}
