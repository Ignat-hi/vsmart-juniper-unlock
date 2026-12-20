__int64 __fastcall sub_17FA8(__int64 a1)
{
  _QWORD *v2; // x0
  __int64 v3; // x23
  _QWORD *v4; // x19
  __int64 v5; // x24
  __int64 v6; // x0
  __int64 v7; // x20
  __int64 v8; // x0
  __int64 v9; // x20
  __int64 (__fastcall *v10)(__int64, const char *, _QWORD, __int64); // x26
  __int64 v11; // x0
  unsigned int v12; // w22

  v2 = (_QWORD *)sub_1370(a1);
  v3 = *v2;
  v4 = v2;
  *v2 -= 16LL;
  v5 = qword_571A8;
  *(_QWORD *)(v3 - 8) = qword_571A8;
  v6 = (*((__int64 (__fastcall **)(__int64 *, _QWORD))off_6B330 + 40))(qword_55FF0, 0);
  if ( v6 != 0 )
  {
    v7 = v6;
    v8 = sub_286C4(v6);
    if ( (_BYTE)v8 != 0 )
    {
      v8 = sub_286F0(0x80000000LL);
      if ( (_BYTE)v8 != 0 )
        v8 = sub_2824C(0x80000000LL, "Unable to locate NandPartiGuid protocol: %r\n", v7);
    }
  }
  else
  {
    v9 = *(_QWORD *)(v3 - 16);
    v10 = *(__int64 (__fastcall **)(__int64, const char *, _QWORD, __int64))(v9 + 8);
    v11 = sub_29B34("m");
    v12 = v11;
    if ( (unsigned __int64)(2 * v11 + 2) >= 0xB )
      sub_2AB8C("StrLen", 800);
    v8 = v10(v9, "m", v12, a1);
    v7 = v8;
    if ( v8 != 0 )
    {
      v8 = sub_286C4(v8);
      if ( (_BYTE)v8 != 0 )
      {
        v8 = sub_286F0(0x80000000LL);
        if ( (_BYTE)v8 != 0 )
          v8 = sub_2824C(0x80000000LL, "NandPartiGuid GenGuid failed with: %r\n", v7);
      }
    }
  }
  if ( v5 != *(_QWORD *)(v3 - 8) )
  {
    sub_D774(v8);
    __udf(0);
  }
  *v4 = v3;
  return v7;
}
