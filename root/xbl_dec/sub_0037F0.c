__int64 sub_37F0()
{
  __int64 (__fastcall *v0)(void *, _QWORD, __int64 *); // x10
  __int64 v1; // x9
  __int64 v2; // x0
  unsigned int v3; // w10
  __int64 v6; // [xsp+8h] [xbp-78h] BYREF
  __int64 v7; // [xsp+10h] [xbp-70h]
  __int64 v8; // [xsp+18h] [xbp-68h]
  __int64 v9; // [xsp+20h] [xbp-60h]
  _BYTE v10[80]; // [xsp+28h] [xbp-58h] BYREF
  __int64 v11; // [xsp+78h] [xbp-8h] BYREF

  v11 = 0;
  sub_6D98(v10, 0, 80);
  v9 = 0;
  v0 = *((__int64 (__fastcall **)(void *, _QWORD, __int64 *))off_E2D0 + 40);
  v7 = 0;
  v8 = 0;
  v6 = 0;
  v1 = v0(&unk_E0D8, 0, &v11);
  if ( v1 < 0 )
  {
    sub_5214(0x80000000LL, "VB: readSecurityState: Locate SCM Status: (0x%x)\r\n", v1);
    return 0xFFFFFFFFLL;
  }
  v2 = (*(__int64 (__fastcall **)(__int64, __int64, _QWORD, _BYTE *, __int64 *))(v11 + 56))(v11, 33555972, 0, v10, &v6);
  if ( v2 < 0 )
  {
    sub_5214(0x80000000LL, "VB: readSecurityState: ScmSipSysCall Status: (0x%x)\r\n", v2);
    return 0xFFFFFFFFLL;
  }
  if ( v6 == 1 )
    v3 = v7;
  else
    v3 = 0;
  if ( v6 == 1 && v2 == 0 )
    return v3;
  else
    return 0xFFFFFFFFLL;
}
